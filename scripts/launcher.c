// Isolated entry point for the copy of CPython distributed in the macOS app.
// No PATH search, environment-based Python packages, or system site directory.
#include <Python.h>
#include <mach-o/dyld.h>
#include <limits.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

static void check(PyStatus status) {
    if (PyStatus_Exception(status)) Py_ExitStatusException(status);
}

int main(int argc, char **argv) {
    char executable[PATH_MAX], root[PATH_MAX], path[PATH_MAX];
    uint32_t capacity = sizeof executable;
    if (_NSGetExecutablePath(executable, &capacity) || !realpath(executable, root)) {
        perror("Cannot locate the PaperAlong CLI");
        return 1;
    }
    char *last = strrchr(root, '/');
    if (!last) return 1;
    *last = 0;
    // Finder can launch the app without a UTF-8 locale.
    PyPreConfig pre;
    PyPreConfig_InitIsolatedConfig(&pre);
    pre.utf8_mode = 1;
    check(Py_PreInitialize(&pre));
    PyConfig config;
    PyConfig_InitIsolatedConfig(&config);
    config.site_import = 0;
    config.write_bytecode = 0;
    config.parse_argv = 0;
    config.module_search_paths_set = 1;
    check(PyConfig_SetBytesString(&config, &config.program_name, executable));
    check(PyConfig_SetBytesArgv(&config, argc, argv));
    const char *folders[] = {"stdlib.zip", "Modules", "", NULL};
    for (int i = 0; folders[i]; ++i) {
        if (snprintf(path, sizeof path, "%s/%s", root, folders[i]) >= (int)sizeof path) return 1;
        wchar_t *item = Py_DecodeLocale(path, NULL);
        if (!item) return 1;
        check(PyWideStringList_Append(&config.module_search_paths, item));
        PyMem_RawFree(item);
    }
    if (snprintf(path, sizeof path, "%s/reading.py", root) >= (int)sizeof path) return 1;
    check(PyConfig_SetBytesString(&config, &config.run_filename, path));
    check(Py_InitializeFromConfig(&config));
    PyConfig_Clear(&config);
    return Py_RunMain();
}
