import java.util.Properties
import java.io.FileInputStream

plugins {
    id("com.android.application")
    id("dev.flutter.flutter-gradle-plugin")
    id("com.chaquo.python")
}

val keystoreProperties = Properties()
val keystorePropertiesFile = rootProject.file("key.properties")
if (keystorePropertiesFile.exists()) {
    keystoreProperties.load(FileInputStream(keystorePropertiesFile))
}

// Which CPU architectures the embedded CPython is built for. CI passes this:
// the APK he installs is arm64-v8a only (small download); the screenshot job
// builds x86_64 so it can run on the emulator.
val pyAbis: List<String> =
    (project.findProperty("pyAbis") as String? ?: "arm64-v8a").split(",")

android {
    namespace = "com.sasahussein.pyra"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "com.sasahussein.pyra"
        minSdk = 24
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
        ndk {
            // Flutter's own defaults would add armeabi-v7a, which this Python
            // build does not support, so replace the set instead of appending.
            abiFilters.clear()
            abiFilters.addAll(pyAbis)
        }
    }

    signingConfigs {
        create("release") {
            if (keystorePropertiesFile.exists()) {
                keyAlias = keystoreProperties["keyAlias"] as String
                keyPassword = keystoreProperties["keyPassword"] as String
                storeFile = file(keystoreProperties["storeFile"] as String)
                storePassword = keystoreProperties["storePassword"] as String
            }
        }
    }

    buildTypes {
        release {
            signingConfig = if (keystorePropertiesFile.exists()) {
                signingConfigs.getByName("release")
            } else {
                signingConfigs.getByName("debug")
            }
            isMinifyEnabled = false
            isShrinkResources = false
        }
    }

    // The Python wheels carry their own data files; keeping them uncompressed
    // avoids a slow first-launch unpack.
    packaging {
        jniLibs {
            useLegacyPackaging = true
        }
    }

    lint {
        checkReleaseBuilds = false
        abortOnError = false
    }
}

chaquopy {
    defaultConfig {
        version = "3.12"
        // The pip step runs a host CPython of the same minor version; the CI
        // image does not ship 3.12 by default, so the workflow installs it and
        // we point at it explicitly.
        buildPython("python3.12")
        pip {
            // Compiled for Android by Chaquopy's wheel repository: these are
            // real native builds, not pure-Python stand-ins.
            install("numpy")
            install("pandas")
            install("matplotlib")
            install("requests")
            install("pillow")
            // The linter and the formatter the editor calls on every pause.
            install("pyflakes")
            install("pycodestyle")
            install("autopep8")
            install("black")
            install("isort")
        }
    }
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

flutter {
    source = "../.."
}
