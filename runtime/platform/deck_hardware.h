#pragma once

#include <stdatomic.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

// Read the host's DMI identity, even when Steam Input hides the built-in controller.
static inline int deck_hardware(void) {
    static _Atomic int cached = -1;
    const char *root = getenv("SAVAGEWIND_DMI_ROOT");
    char path[1024];
    int override = root && *root;
    if (cached >= 0 && !override) return cached;
    if (!override) root = "/sys/class/dmi/id";
    if (snprintf(path, sizeof path, "%s/sys_vendor", root) >= (int)sizeof path) return override ? 0 : (cached = 0);
    FILE *f = fopen(path, "re");
    if (!f) return override ? 0 : (cached = 0);
    char vendor[64] = {0};
    size_t read = fread(vendor, 1, sizeof vendor - 1, f);
    fclose(f);
    while (read && (vendor[read - 1] == '\n' || vendor[read - 1] == '\r')) vendor[--read] = 0;
    int deck = strcmp(vendor, "Valve") ? 0 : 1;
    if (!override) cached = deck;
    return deck;
}
