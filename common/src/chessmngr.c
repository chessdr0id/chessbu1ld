#define _POSIX_C_SOURCE 200809L

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <ctype.h>
#include <time.h>
#include <errno.h>
#include <unistd.h>
#include <sys/reboot.h>
#include <sys/system_properties.h>

#define CHESSINFO "/system/chessdr0id/info.env"
#define MAX_LINE 512
#define MAX_VALUE 128

typedef struct {
    char version[MAX_VALUE];
    char device[MAX_VALUE];
} ChessInfo;

static char android_sdk[PROP_VALUE_MAX];
static char android_release[PROP_VALUE_MAX];

static char *trim(char *str) {
    while (isspace((unsigned char)*str))
        str++;

    char *end = str + strlen(str);

    while (end > str && isspace((unsigned char)end[-1]))
        *--end = '\0';

    return str;
}

static int load_chessinfo(ChessInfo *info) {
    FILE *file = fopen(CHESSINFO, "r");

    if (!file) {
        fprintf(stderr,
            "ChessMngr: Cannot open chessinfo.env: %s\n",
            strerror(errno));
        return -1;
    }

    char line[MAX_LINE];
    int version_found = 0;
    int device_found = 0;

    while (fgets(line, sizeof(line), file)) {
        if (!strchr(line, '\n') && !feof(file)) {
            fprintf(stderr, "ChessMngr: Invalid line (too long).\n");
            fclose(file);
            return -1;
        }

        char *entry = trim(line);

        if (*entry == '\0' || *entry == '#')
            continue;

        char *separator = strchr(entry, '=');

        if (!separator)
            continue;

        *separator = '\0';

        char *key = trim(entry);
        char *value = trim(separator + 1);

        if (strcmp(key, "CHESSDROID_VERSION") == 0) {
            if (!*value || strlen(value) >= MAX_VALUE)
                goto invalid;

            snprintf(info->version, sizeof(info->version), "%s", value);
            version_found = 1;
        }

        else if (strcmp(key, "CHESSDROID_DEVICE") == 0) {
            if (!*value || strlen(value) >= MAX_VALUE)
                goto invalid;

            snprintf(info->device, sizeof(info->device), "%s", value);
            device_found = 1;
        }
    }

    if (ferror(file)) {
        fprintf(stderr, "ChessMngr: Error reading chessinfo.env.\n");
        fclose(file);
        return -1;
    }

    fclose(file);

    if (!version_found || !device_found) {
        fprintf(stderr,
            "ChessMngr: Missing required variables in chessinfo.env.\n");
        return -1;
    }

    return 0;

invalid:
    fprintf(stderr, "ChessMngr: Invalid chessinfo.env value.\n");
    fclose(file);
    return -1;
}

static void load_android_properties(void) {
    __system_property_get("ro.build.version.sdk", android_sdk);
    __system_property_get("ro.build.version.release", android_release);
}

static void show_info(const ChessInfo *info) {
    time_t now = time(NULL);
    struct tm local;

    printf("ChessDroid Information\n");
    printf("======================\n");

    printf("Version: %s\n", info->version);
    printf("Device: %s\n", info->device);
    printf("Android SDK: %s\n",
        *android_sdk ? android_sdk : "Unknown");
    printf("Android Release: %s\n",
        *android_release ? android_release : "Unknown");

    if (localtime_r(&now, &local)) {
        char date[128];

        if (strftime(date, sizeof(date),
            "%A, %d/%m/%Y", &local))
            printf("Date: %s (DD/MM/YYYY)\n", date);
    }
}

static void show_help(const ChessInfo *info) {
    printf("Chess Manager 0.2 (ChessDroid %s)\n", info->version);
    printf("Usage: chessmngr <command>\n\n");

    printf("Commands:\n");
    printf("  help      Show this help\n");
    printf("  reboot    Reboot this device\n");
    printf("  shutdown  Power off this device\n");
    printf("  info      Show ChessDroid information\n");
    printf("  update    Update ChessDroid (not implemented)\n");
}

static int do_reboot(void) {
    printf("ChessMngr: Rebooting device...\n");

    if (reboot(RB_AUTOBOOT) == -1) {
        perror("ChessMngr: reboot failed");
        return 1;
    }

    return 0;
}

static int do_shutdown(void) {
    printf("ChessMngr: Shutting down device...\n");

    if (reboot(RB_POWER_OFF) == -1) {
        perror("ChessMngr: shutdown failed");
        return 1;
    }

    return 0;
}

int main(int argc, char **argv) {
    ChessInfo info = {0};

    /* Required configuration validation */
    if (load_chessinfo(&info) != 0) {
        fprintf(stderr,
            "ChessMngr: ChessDroid configuration unavailable. Exiting.\n");
        return 1;
    }

    load_android_properties();

    if (argc < 2) {
        show_help(&info);
        return 0;
    }

    if (strcmp(argv[1], "help") == 0) {
        show_help(&info);
    }

    else if (strcmp(argv[1], "info") == 0) {
        show_info(&info);
    }

    else if (strcmp(argv[1], "reboot") == 0) {
        return do_reboot();
    }

    else if (strcmp(argv[1], "shutdown") == 0) {
        return do_shutdown();
    }

    else if (strcmp(argv[1], "update") == 0) {
        fprintf(stderr,
            "ChessMngr: Function not implemented! Exiting with code 100.\n");
        return 100;
    }

    else {
        fprintf(stderr, "ChessMngr: Unknown command: %s\n", argv[1]);
        show_help(&info);
        return 2;
    }

    return 0;
}
