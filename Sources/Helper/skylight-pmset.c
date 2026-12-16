#include <stdio.h>
#include <string.h>
#include <unistd.h>

/*
 * skylight-pmset: minimal, tightly scoped privileged helper for Skylight.
 * Installed root-owned (0755) under /Library/PrivilegedHelperTools/local.daikin.air.ha-menu.pmset.
 * Accepts only four fixed actions ("on", "off", "display-sleep", "status") and
 * directly execve's /usr/bin/pmset with a minimal PATH and no shell.
 */
int main(int argc, char *argv[]) {
    if (argc != 2) {
        fprintf(stderr, "Usage: skylight-pmset <on|off|display-sleep|status>\n");
        return 2;
    }

    char *const clean_env[] = {
        "PATH=/usr/bin:/bin",
        NULL
    };

    if (strcmp(argv[1], "on") == 0) {
        if (geteuid() != 0) {
            fprintf(stderr, "root privileges required\n");
            return 1;
        }
        char *const args[] = { "/usr/bin/pmset", "-a", "disablesleep", "1", NULL };
        execve("/usr/bin/pmset", args, clean_env);
        perror("execve pmset on failed");
        return 1;
    }

    if (strcmp(argv[1], "off") == 0) {
        if (geteuid() != 0) {
            fprintf(stderr, "root privileges required\n");
            return 1;
        }
        char *const args[] = { "/usr/bin/pmset", "-a", "disablesleep", "0", NULL };
        execve("/usr/bin/pmset", args, clean_env);
        perror("execve pmset off failed");
        return 1;
    }

    if (strcmp(argv[1], "display-sleep") == 0) {
        char *const args[] = { "/usr/bin/pmset", "displaysleepnow", NULL };
        execve("/usr/bin/pmset", args, clean_env);
        perror("execve pmset displaysleepnow failed");
        return 1;
    }

    if (strcmp(argv[1], "status") == 0) {
        char *const args[] = { "/usr/bin/pmset", "-g", NULL };
        execve("/usr/bin/pmset", args, clean_env);
        perror("execve pmset status failed");
        return 1;
    }

    fprintf(stderr, "Unsupported command: %s\n", argv[1]);
    return 2;
}
