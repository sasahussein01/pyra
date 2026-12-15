/*
 * tkrenderer.c - real Tk, driven by the app's tkinter layer.
 *
 * SDL runs SDL_main on its own thread. That is where Tcl and Tk are
 * initialized, and where Tk's event loop runs. The app's Kotlin side pushes Tcl
 * commands in through nativeEval; they wait in a queue and a Tcl timer drains
 * them on this thread, because a Tcl interpreter belongs to one thread.
 *
 * A widget that fires calls the Tcl command ::pyra_fire with its widget id,
 * which comes straight back to Kotlin, and from there to Python through the
 * same tk_event door Flutter uses.
 */

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>
#include <pthread.h>
#include <android/log.h>
#include <jni.h>

#include "tcl.h"
#include "tk.h"

#define TAG "pyra-tk"
#define LOG(...) __android_log_print(ANDROID_LOG_INFO, TAG, __VA_ARGS__)

static Tcl_Interp *interp = NULL;
static JavaVM *jvm = NULL;
static jobject tk_activity = NULL;

/* ---- the queue of Tcl commands waiting for the interpreter -------------- */

typedef struct Pending {
    struct Pending *next;
    char *text;
} Pending;

static Pending *head = NULL;
static Pending *tail = NULL;
static pthread_mutex_t lock = PTHREAD_MUTEX_INITIALIZER;

static void
enqueue(const char *text)
{
    Pending *p = (Pending *) malloc(sizeof(Pending));
    if (p == NULL) {
	return;
    }
    p->next = NULL;
    p->text = strdup(text);
    pthread_mutex_lock(&lock);
    if (tail == NULL) {
	head = tail = p;
    } else {
	tail->next = p;
	tail = p;
    }
    pthread_mutex_unlock(&lock);
}

static char *
dequeue(void)
{
    char *text = NULL;

    pthread_mutex_lock(&lock);
    if (head != NULL) {
	Pending *p = head;
	head = p->next;
	if (head == NULL) {
	    tail = NULL;
	}
	text = p->text;
	free(p);
    }
    pthread_mutex_unlock(&lock);
    return text;
}

/* ---- talking back to Kotlin --------------------------------------------- */

static int
fire(ClientData cd, Tcl_Interp *ip, int argc, const char **argv)
{
    int id = 0;

    (void) cd;
    if (argc >= 2) {
	id = atoi(argv[1]);
    }
    LOG("widget %d fired", id);

    JNIEnv *env = NULL;
    int attached = 0;
    if (jvm == NULL) {
	Tcl_SetResult(ip, "no jvm", TCL_STATIC);
	return TCL_ERROR;
    }
    if ((*jvm)->GetEnv(jvm, (void **) &env, JNI_VERSION_1_6) != JNI_OK) {
	if ((*jvm)->AttachCurrentThread(jvm, &env, NULL) != JNI_OK) {
	    Tcl_SetResult(ip, "no env", TCL_STATIC);
	    return TCL_ERROR;
	}
	attached = 1;
    }
    jclass cls = (*env)->FindClass(env, "com/sasahussein/pyra/TkHost");
    if (cls != NULL) {
	jmethodID mid = (*env)->GetStaticMethodID(env, cls, "event", "(I)V");
	if (mid != NULL) {
	    (*env)->CallStaticVoidMethod(env, cls, mid, (jint) id);
	}
	(*env)->DeleteLocalRef(env, cls);
    }
    if ((*env)->ExceptionCheck(env)) {
	(*env)->ExceptionClear(env);
    }
    if (attached) {
	(*jvm)->DetachCurrentThread(jvm);
    }
    Tcl_ResetResult(ip);
    return TCL_OK;
}

/* ---- draining the queue from Tk's event loop ---------------------------- */

static void
pump(ClientData cd)
{
    char *text;
    int n = 0;

    (void) cd;
    while ((text = dequeue()) != NULL) {
	if (interp != NULL) {
	    int rc = Tcl_Eval(interp, text);
	    if (rc != TCL_OK) {
		LOG("tcl error: %s  <-  %s", Tcl_GetStringResult(interp), text);
	    }
	}
	free(text);
	if (++n > 200) {
	    break;
	}
    }
    Tcl_CreateTimerHandler(16, pump, NULL);
}

/* The opt-in probe runs CPython on the thread SDL already owns. */
static int
probe_native_tk(void)
{
    JNIEnv *env = NULL;
    if (!jvm || (*jvm)->GetEnv(jvm, (void **) &env, JNI_VERSION_1_6) != JNI_OK) {
        return 0;
    }
    jclass cls = (*env)->FindClass(env, "com/sasahussein/pyra/TkActivity");
    if (cls == NULL) {
        if ((*env)->ExceptionCheck(env)) (*env)->ExceptionClear(env);
        return 0;
    }
    jmethodID method = (*env)->GetStaticMethodID(env, cls, "runNativeProbe", "()Z");
    jboolean consumed = JNI_FALSE;
    if (method != NULL) consumed = (*env)->CallStaticBooleanMethod(env, cls, method);
    if ((*env)->ExceptionCheck(env)) {
        (*env)->ExceptionDescribe(env);
        (*env)->ExceptionClear(env);
    }
    (*env)->DeleteLocalRef(env, cls);
    return consumed == JNI_TRUE;
}

/* ---- the native entry point SDL runs ----------------------------------- */

int
SDL_main(int argc, char *argv[])
{
    (void) argc;
    (void) argv;

    putenv("DISPLAY=:0.0");
    Tcl_FindExecutable("wish");
    if (probe_native_tk()) return 0;
    interp = Tcl_CreateInterp();
    Tcl_SetVar(interp, "argv0", "wish", TCL_GLOBAL_ONLY);
    Tcl_SetVar(interp, "argv", "", TCL_GLOBAL_ONLY);
    Tcl_SetVar(interp, "argc", "0", TCL_GLOBAL_ONLY);
    Tcl_SetVar(interp, "tcl_interactive", "0", TCL_GLOBAL_ONLY);

    if (Tcl_Init(interp) != TCL_OK) {
	LOG("Tcl_Init failed: %s", Tcl_GetStringResult(interp));
	return 1;
    }
    if (Tk_Init(interp) != TCL_OK) {
	LOG("Tk_Init failed: %s", Tcl_GetStringResult(interp));
	return 1;
    }
    Tcl_StaticPackage(interp, "Tk", Tk_Init, Tk_SafeInit);
    LOG("tk %s up, library %s", Tcl_GetVar(interp, "tk_version", TCL_GLOBAL_ONLY),
	Tcl_GetVar(interp, "tk_library", TCL_GLOBAL_ONLY));

    Tcl_CreateCommand(interp, "::pyra_fire", fire, NULL, NULL);
    Tcl_Eval(interp, "wm title . {Pyra}");
    Tcl_Eval(interp, "set ::pyra_root .");
    Tcl_CreateTimerHandler(16, pump, NULL);

    Tk_MainLoop();
    LOG("Tk event loop returned");
    return 0;
}

/* ---- JNI: one Tcl command from Kotlin ---------------------------------- */

JNIEXPORT jint JNICALL
JNI_OnLoad(JavaVM *vm, void *reserved)
{
    (void) reserved;
    jvm = vm;
    return JNI_VERSION_1_6;
}

JNIEXPORT void JNICALL
Java_com_sasahussein_pyra_TkActivity_nativeEval(JNIEnv *env, jclass cls,
						jstring tcl)
{
    const char *text;

    (void) cls;
    if (tcl == NULL) {
	return;
    }
    text = (*env)->GetStringUTFChars(env, tcl, NULL);
    if (text != NULL) {
	enqueue(text);
	(*env)->ReleaseStringUTFChars(env, tcl, text);
    }
}
