# Import completion data

The ranked project source is the [30-day PyPI download ranking](https://hugovk.github.io/top-pypi-packages/top-pypi-packages-30-days.min.json) from the Top PyPI Packages project (ClickHouse). The bundled snapshot reports `2026-12-01 06:58:41` and 15,000 ranked projects. Download counts measure downloads, not users or installs on a particular device.

The existing Packages index keeps the 15,000 project names. The editor does not turn distribution names into guessed Python imports. `python3 scripts/build_import_catalog.py` walks the first 160 projects of the download ranking, checks the current PyPI release metadata, and extracts actual module names from bounded wheel files or their top-level metadata. Projects without usable module data are skipped. This snapshot yielded 149 distinct module names in project-download order. An import suggestion does not install a package. The standard-library module list comes from the on-device CPython runtime.

For `from X import Y`, the app parses source from the installed module's loader without importing it or executing its code. When source is unavailable, a CPython 3.12.15 source snapshot supplies literal `__all__` data for 128 top-level standard-library modules. The app omits members it can't verify. The installed package can still expose other names dynamically; this is not runtime introspection.
