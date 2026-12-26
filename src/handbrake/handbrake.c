/*
 * handbrake: USB handbrake to virtual joystick named "Handbrake".
 *
 * The bridge reads the first interrupt IN endpoint of the selected USB
 * handbrake and copies its single axis into a uinput joystick. The virtual
 * joystick is created when the service starts, so the game sees a device
 * called Handbrake even when the handbrake is not connected. The device ID
 * comes from /etc/handbrake.conf (DEVICE=1021:1888); without that file the
 * default 1021:1888 is used.
 */
#include <errno.h>
#include <fcntl.h>
#include <linux/input.h>
#include <linux/uinput.h>
#include <libusb-1.0/libusb.h>
#include <signal.h>
#include <stdbool.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/ioctl.h>
#include <time.h>
#include <unistd.h>

#define DEFAULT_VENDOR 0x1021
#define DEFAULT_PRODUCT 0x1888
#define CONFIG_PATH "/etc/handbrake.conf"

#define AXIS_MIN 0
#define AXIS_MAX 32767
#define REPORT_MAX 64
#define READ_TIMEOUT_MS 2000
#define RETRY_DELAY_MS 2000

static const char *const DEVICE_NAME = "Handbrake";
static const uint16_t BUTTON_CODES[3] = { BTN_TRIGGER, BTN_THUMB, BTN_THUMB2 };
static const uint16_t AXIS_CODES[2] = { ABS_X, ABS_Y };

struct device_id {
    uint16_t vendor;
    uint16_t product;
};

struct report {
    uint8_t buttons;
    uint32_t x;
    uint32_t y;
    int axis_bits;
};

struct state {
    uint8_t buttons;
    int x;
    int y;
};

static volatile sig_atomic_t stop_requested = 0;

static void on_signal(int signum)
{
    (void)signum;
    stop_requested = 1;
}

static bool parse_device_id(const char *text, struct device_id *id)
{
    unsigned int vendor = 0;
    unsigned int product = 0;
    char extra = 0;

    if (sscanf(text, "%4x:%4x%c", &vendor, &product, &extra) != 2)
        return false;
    if (vendor > 0xffff || product > 0xffff)
        return false;
    id->vendor = (uint16_t)vendor;
    id->product = (uint16_t)product;
    return true;
}

static struct device_id load_device_id(void)
{
    struct device_id id = { DEFAULT_VENDOR, DEFAULT_PRODUCT };
    FILE *file = fopen(CONFIG_PATH, "r");
    char line[256];

    if (!file)
        return id;
    while (fgets(line, sizeof(line), file)) {
        char *p = line;
        char *eq;
        char *key;
        char *key_end;
        char *value;
        char *value_end;
        struct device_id parsed;

        while (*p == ' ' || *p == '\t')
            p++;
        if (*p == '#' || *p == '\n' || *p == '\0')
            continue;
        eq = strchr(p, '=');
        if (!eq)
            continue;
        key = p;
        key_end = eq;
        while (key_end > key && (key_end[-1] == ' ' || key_end[-1] == '\t'))
            key_end--;
        *key_end = '\0';
        if (strcmp(key, "DEVICE") != 0)
            continue;
        value = eq + 1;
        while (*value == ' ' || *value == '\t')
            value++;
        value_end = value;
        while (*value_end && *value_end != '\n' && *value_end != '\r' &&
               *value_end != ' ' && *value_end != '\t')
            value_end++;
        *value_end = '\0';
        if (parse_device_id(value, &parsed))
            id = parsed;
        break;
    }
    fclose(file);
    return id;
}

/*
 * Decode one input report. Single-axis handbrakes send the button byte
 * first, then the axis as a 16-bit little-endian value at bytes 1 and 2.
 * Some devices add a second axis (bytes 3 and 4) and some older ones use a
 * single 8-bit axis byte.
 */
static bool parse_report(const uint8_t *data, int len, struct report *out)
{
    if (len < 2)
        return false;
    memset(out, 0, sizeof(*out));
    out->buttons = data[0] & 0x07;
    if (len >= 5) {
        out->x = (uint32_t)data[1] | ((uint32_t)data[2] << 8);
        out->y = (uint32_t)data[3] | ((uint32_t)data[4] << 8);
        out->axis_bits = 16;
    } else if (len >= 3) {
        out->x = (uint32_t)data[1] | ((uint32_t)data[2] << 8);
        out->axis_bits = 16;
    } else {
        out->x = data[1];
        out->axis_bits = 8;
    }
    return true;
}

static int axis_to_abs(uint32_t raw, int bits, bool full16)
{
    if (bits == 8)
        return (int)((raw * AXIS_MAX + 127u) / 255u);
    if (full16)
        return (int)(((uint64_t)raw * AXIS_MAX + 32767u) / 65535u);
    if (raw > AXIS_MAX)
        return AXIS_MAX;
    return (int)raw;
}

static int create_uinput(const struct device_id *id)
{
    int fd = open("/dev/uinput", O_WRONLY | O_NONBLOCK | O_CLOEXEC);
    struct uinput_setup setup;
    int i;

    if (fd < 0) {
        fprintf(stderr, "[Handbrake] cannot open /dev/uinput: %s\n", strerror(errno));
        return -1;
    }
    if (ioctl(fd, UI_SET_EVBIT, EV_KEY) < 0 ||
        ioctl(fd, UI_SET_EVBIT, EV_ABS) < 0) {
        fprintf(stderr, "[Handbrake] cannot set uinput event types: %s\n", strerror(errno));
        close(fd);
        return -1;
    }
    for (i = 0; i < 3; i++) {
        if (ioctl(fd, UI_SET_KEYBIT, BUTTON_CODES[i]) < 0) {
            fprintf(stderr, "[Handbrake] cannot set uinput buttons: %s\n", strerror(errno));
            close(fd);
            return -1;
        }
    }
    for (i = 0; i < 2; i++) {
        struct uinput_abs_setup abs_setup;

        if (ioctl(fd, UI_SET_ABSBIT, AXIS_CODES[i]) < 0) {
            fprintf(stderr, "[Handbrake] cannot set uinput axes: %s\n", strerror(errno));
            close(fd);
            return -1;
        }
        memset(&abs_setup, 0, sizeof(abs_setup));
        abs_setup.code = AXIS_CODES[i];
        abs_setup.absinfo.value = AXIS_MIN;
        abs_setup.absinfo.minimum = AXIS_MIN;
        abs_setup.absinfo.maximum = AXIS_MAX;
        if (ioctl(fd, UI_ABS_SETUP, &abs_setup) < 0) {
            fprintf(stderr, "[Handbrake] cannot set uinput axis range: %s\n", strerror(errno));
            close(fd);
            return -1;
        }
    }
    memset(&setup, 0, sizeof(setup));
    snprintf(setup.name, sizeof(setup.name), "%s", DEVICE_NAME);
    setup.id.bustype = BUS_USB;
    setup.id.vendor = id->vendor;
    setup.id.product = id->product;
    setup.id.version = 1;
    if (ioctl(fd, UI_DEV_SETUP, &setup) < 0 ||
        ioctl(fd, UI_DEV_CREATE) < 0) {
        fprintf(stderr, "[Handbrake] cannot create the virtual joystick: %s\n", strerror(errno));
        close(fd);
        return -1;
    }
    return fd;
}

static void add_event(struct input_event *events, size_t *count, uint16_t type,
                      uint16_t code, int32_t value)
{
    struct input_event *event = &events[(*count)++];

    memset(event, 0, sizeof(*event));
    event->type = type;
    event->code = code;
    event->value = value;
}

static void emit_state(int uinput_fd, struct state *current, const struct state *next)
{
    struct input_event events[8];
    size_t count = 0;
    int i;
    ssize_t written;

    for (i = 0; i < 3; i++) {
        int before = (current->buttons >> i) & 1;
        int after = (next->buttons >> i) & 1;

        if (before != after)
            add_event(events, &count, EV_KEY, BUTTON_CODES[i], after);
    }
    if (current->x != next->x)
        add_event(events, &count, EV_ABS, ABS_X, next->x);
    if (current->y != next->y)
        add_event(events, &count, EV_ABS, ABS_Y, next->y);
    if (count == 0)
        return;
    add_event(events, &count, EV_SYN, SYN_REPORT, 0);
    written = write(uinput_fd, events, count * sizeof(events[0]));
    if (written < 0 && errno != EAGAIN)
        fprintf(stderr, "[Handbrake] cannot write joystick events: %s\n", strerror(errno));
    *current = *next;
}

static void sleep_interruptible(int milliseconds)
{
    struct timespec delay = { 0, 100 * 1000 * 1000 };
    int remaining = milliseconds;

    while (remaining > 0 && !stop_requested) {
        int step = remaining > 100 ? 100 : remaining;
        delay.tv_sec = 0;
        delay.tv_nsec = (long)step * 1000000L;
        nanosleep(&delay, NULL);
        remaining -= step;
    }
}

static libusb_device_handle *open_device(libusb_context *context,
                                         const struct device_id *id,
                                         unsigned char *endpoint)
{
    libusb_device_handle *handle;
    libusb_device *device;
    struct libusb_config_descriptor *config = NULL;
    unsigned char read_endpoint = 0x81;

    handle = libusb_open_device_with_vid_pid(context, id->vendor, id->product);
    if (!handle)
        return NULL;
    (void)libusb_set_auto_detach_kernel_driver(handle, 1);
    if (libusb_kernel_driver_active(handle, 0) == 1)
        (void)libusb_detach_kernel_driver(handle, 0);
    if (libusb_claim_interface(handle, 0) < 0) {
        libusb_close(handle);
        return NULL;
    }
    device = libusb_get_device(handle);
    if (libusb_get_active_config_descriptor(device, &config) == 0 && config != NULL) {
        if (config->bNumInterfaces > 0 && config->interface[0].num_altsetting > 0) {
            const struct libusb_interface_descriptor *alt =
                &config->interface[0].altsetting[0];
            int i;

            for (i = 0; i < alt->bNumEndpoints; i++) {
                const struct libusb_endpoint_descriptor *candidate = &alt->endpoint[i];

                if ((candidate->bEndpointAddress & LIBUSB_ENDPOINT_DIR_MASK) ==
                        LIBUSB_ENDPOINT_IN &&
                    (candidate->bmAttributes & LIBUSB_TRANSFER_TYPE_MASK) ==
                        LIBUSB_TRANSFER_TYPE_INTERRUPT) {
                    read_endpoint = candidate->bEndpointAddress;
                    break;
                }
            }
        }
        libusb_free_config_descriptor(config);
    }
    *endpoint = read_endpoint;
    return handle;
}

static int bridge(libusb_device_handle *handle, unsigned char endpoint,
                  int uinput_fd, struct state *state)
{
    uint8_t buffer[REPORT_MAX];
    bool full16 = false;
    bool first = true;

    while (!stop_requested) {
        int transferred = 0;
        int rc;
        struct report report;
        struct state next;

        rc = libusb_interrupt_transfer(handle, endpoint, buffer, sizeof(buffer),
                                       &transferred, READ_TIMEOUT_MS);
        if (rc == LIBUSB_ERROR_TIMEOUT || rc == LIBUSB_ERROR_INTERRUPTED)
            continue;
        if (rc != 0)
            return rc;
        if (transferred <= 0 || !parse_report(buffer, transferred, &report))
            continue;
        if (report.axis_bits == 16 && (report.x > AXIS_MAX || report.y > AXIS_MAX))
            full16 = true;
        next.buttons = report.buttons;
        next.x = axis_to_abs(report.x, report.axis_bits, full16);
        next.y = axis_to_abs(report.y, report.axis_bits, full16);
        if (first) {
            fprintf(stderr, "[Handbrake] first report: buttons=0x%x x=%d y=%d\n",
                    report.buttons, next.x, next.y);
            first = false;
        }
        emit_state(uinput_fd, state, &next);
    }
    return 0;
}

int main(int argc, char **argv)
{
    struct device_id id = load_device_id();
    struct sigaction action;
    libusb_context *context = NULL;
    int uinput_fd;
    bool error_logged = false;

    if (argc == 3 && strcmp(argv[1], "--device") == 0) {
        if (!parse_device_id(argv[2], &id)) {
            fprintf(stderr, "Usage: %s [--device VID:PID]\n", argv[0]);
            return 2;
        }
    } else if (argc != 1) {
        fprintf(stderr, "Usage: %s [--device VID:PID]\n", argv[0]);
        return 2;
    }

    memset(&action, 0, sizeof(action));
    action.sa_handler = on_signal;
    sigemptyset(&action.sa_mask);
    sigaction(SIGTERM, &action, NULL);
    sigaction(SIGINT, &action, NULL);

    uinput_fd = create_uinput(&id);
    if (uinput_fd < 0)
        return 1;

    if (libusb_init(&context) < 0) {
        fprintf(stderr, "[Handbrake] cannot initialize libusb\n");
        ioctl(uinput_fd, UI_DEV_DESTROY);
        close(uinput_fd);
        return 1;
    }

    fprintf(stderr, "[Handbrake] started, waiting for USB device %04x:%04x\n",
            id.vendor, id.product);

    while (!stop_requested) {
        unsigned char endpoint = 0;
        libusb_device_handle *handle = open_device(context, &id, &endpoint);

        if (!handle) {
            if (!error_logged) {
                fprintf(stderr, "[Handbrake] handbrake not available, retrying every %ds\n",
                        RETRY_DELAY_MS / 1000);
                error_logged = true;
            }
            sleep_interruptible(RETRY_DELAY_MS);
            continue;
        }
        error_logged = false;
        fprintf(stderr, "[Handbrake] device opened, virtual joystick active\n");
        {
            struct state state = { 0, 0, 0 };
            struct state neutral = { 0, 0, 0 };
            int rc = bridge(handle, endpoint, uinput_fd, &state);

            emit_state(uinput_fd, &state, &neutral);
            if (!stop_requested) {
                fprintf(stderr, "[Handbrake] device closed (%s), waiting for it\n",
                        libusb_error_name(rc));
            }
        }
        (void)libusb_release_interface(handle, 0);
        libusb_close(handle);
        sleep_interruptible(RETRY_DELAY_MS);
    }

    libusb_exit(context);
    ioctl(uinput_fd, UI_DEV_DESTROY);
    close(uinput_fd);
    return 0;
}
