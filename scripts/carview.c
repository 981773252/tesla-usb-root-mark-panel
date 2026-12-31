// carview - 车机远程屏幕抓取 / 触摸注入（走 XComposite + evdev，无需车机装 Python）
//
// 用法：
//   carview grab <out.jpg|-> [quality]            抓取车机主屏（QtCar 合成窗口）输出 JPEG
//   carview info                                  打印窗口列表与触摸设备 ABS 范围
//   carview tap <x> <y> [dev]                     点击（1920x1200 屏幕坐标）
//   carview swipe <x1> <y1> <x2> <y2> [dev]       滑动
//
// 触摸坐标按触摸屏 ABS_MT_POSITION_X/Y 的 min/max 换算；设备默认 /dev/input/event2。
#include <X11/Xlib.h>
#include <X11/Xutil.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>
#include <fcntl.h>
#include <errno.h>
#include <sys/ioctl.h>
#include <linux/input.h>
#include <jpeglib.h>

#define SCR_W 1920
#define SCR_H 1200

/* Xcomposite 头文件/Link 库不一定在 sysroot 里，用 dlopen 加载车机自带的 libXcomposite.so.1 */
#include <dlfcn.h>
static unsigned long (*pXCompositeNameWindowPixmap)(Display *, Window) = 0;
static void (*pXCompositeRedirectSubwindows)(Display *, Window, int) = 0;
#define CompositeRedirectAutomatic 0
static int load_xcomp(void) {
    if (pXCompositeNameWindowPixmap) return 0;
    void *h = dlopen("libXcomposite.so.1", RTLD_NOW);
    if (!h) h = dlopen("libXcomposite.so", RTLD_NOW);
    if (!h) return -1;
    pXCompositeNameWindowPixmap = (unsigned long (*)(Display *, Window))dlsym(h, "XCompositeNameWindowPixmap");
    pXCompositeRedirectSubwindows = (void (*)(Display *, Window, int))dlsym(h, "XCompositeRedirectSubwindows");
    return pXCompositeNameWindowPixmap ? 0 : -1;
}

static int x_error = 0;
static int on_xerr(Display *d, XErrorEvent *e) { (void)d; (void)e; x_error = 1; return 0; }

static Window find_qtcar(Display *d, Window root, int *out_w, int *out_h) {
    Window r, p, *kids = NULL;
    unsigned n = 0;
    Window best = 0;
    int bw = 0, bh = 0;
    if (!XQueryTree(d, root, &r, &p, &kids, &n)) return 0;
    for (unsigned i = 0; i < n; ++i) {
        XWindowAttributes a;
        if (!XGetWindowAttributes(d, kids[i], &a)) continue;
        char *res = NULL;
        XClassHint ch;
        int isq = 0;
        if (XGetClassHint(d, kids[i], &ch)) {
            if (ch.res_name && strcmp(ch.res_name, "QtCar") == 0) isq = 1;
            if (ch.res_name) XFree(ch.res_name);
            if (ch.res_class) XFree(ch.res_class);
        }
        (void)res;
        if (isq && a.width >= 1000) { best = kids[i]; bw = a.width; bh = a.height; break; }
        if (!best && a.map_state == IsViewable && a.width >= 1000 &&
            (a.width > bw)) { best = kids[i]; bw = a.width; bh = a.height; }
    }
    if (kids) XFree(kids);
    *out_w = bw; *out_h = bh;
    return best;
}

static int grab_jpeg_mem(Display *shared, int quality, int dst_w, unsigned char **outbuf, unsigned long *outlen) {
    Display *d = shared;
    int close_d = 0;
    if (!d) { d = XOpenDisplay(NULL); close_d = 1; }
    if (!d) { fprintf(stderr, "carview: cannot open display\n"); return 1; }
    XSetErrorHandler(on_xerr);
    Window root = DefaultRootWindow(d);
    int w = 0, h = 0;
    Window win = find_qtcar(d, root, &w, &h);
    if (!win) { fprintf(stderr, "carview: no window\n"); if (close_d) XCloseDisplay(d); return 2; }
    if (load_xcomp() != 0) { fprintf(stderr, "carview: libXcomposite not found\n"); if (close_d) XCloseDisplay(d); return 7; }
    x_error = 0;
    Pixmap pm = pXCompositeNameWindowPixmap(d, win);
    XSync(d, False);
    if (x_error || !pm) {
        pXCompositeRedirectSubwindows(d, root, CompositeRedirectAutomatic);
        XSync(d, False);
        x_error = 0;
        pm = pXCompositeNameWindowPixmap(d, win);
        XSync(d, False);
    }
    if (!pm || x_error) { fprintf(stderr, "carview: name window pixmap failed\n"); if (close_d) XCloseDisplay(d); return 3; }
    XImage *img = XGetImage(d, pm, 0, 0, w, h, AllPlanes, ZPixmap);
    if (!img) { fprintf(stderr, "carview: XGetImage failed\n"); if (close_d) XCloseDisplay(d); return 4; }

    int ow = w, oh = h;
    if (dst_w > 0 && dst_w < w) {
        ow = dst_w;
        oh = (int)((long)h * dst_w / w);
        if (oh < 1) oh = 1;
    }
    unsigned char *rgb = (unsigned char *)malloc((size_t)ow * oh * 3);
    if (!rgb) { fprintf(stderr, "carview: oom\n"); XDestroyImage(img); if (close_d) XCloseDisplay(d); return 5; }
    for (int y = 0; y < oh; ++y) {
        int sy = (int)((long)y * h / oh);
        if (sy >= h) sy = h - 1;
        unsigned char *row = (unsigned char *)(img->data + (size_t)sy * img->bytes_per_line);
        unsigned char *o = rgb + (size_t)y * ow * 3;
        if (img->bits_per_pixel == 32) {
            for (int x = 0; x < ow; ++x) {
                int sx = (int)((long)x * w / ow); if (sx >= w) sx = w - 1;
                unsigned char *p = row + (size_t)sx * 4; o[0] = p[2]; o[1] = p[1]; o[2] = p[0]; o += 3;
            }
        } else if (img->bits_per_pixel == 24) {
            for (int x = 0; x < ow; ++x) {
                int sx = (int)((long)x * w / ow); if (sx >= w) sx = w - 1;
                unsigned char *p = row + (size_t)sx * 3; o[0] = p[2]; o[1] = p[1]; o[2] = p[0]; o += 3;
            }
        } else {
            for (int x = 0; x < ow; ++x) { o[0] = o[1] = o[2] = 0; o += 3; }
        }
    }
    XDestroyImage(img);

    struct jpeg_compress_struct cinfo;
    struct jpeg_error_mgr jerr;
    cinfo.err = jpeg_std_error(&jerr);
    jpeg_create_compress(&cinfo);
    unsigned long jlen = 0;
    unsigned char *jbuf = NULL;
    jpeg_mem_dest(&cinfo, &jbuf, &jlen);
    cinfo.image_width = ow;
    cinfo.image_height = oh;
    cinfo.input_components = 3;
    cinfo.in_color_space = JCS_RGB;
    jpeg_set_defaults(&cinfo);
    jpeg_set_quality(&cinfo, quality, TRUE);
    jpeg_start_compress(&cinfo, TRUE);
    while (cinfo.next_scanline < cinfo.image_height) {
        JSAMPROW row = rgb + (size_t)cinfo.next_scanline * ow * 3;
        jpeg_write_scanlines(&cinfo, &row, 1);
    }
    jpeg_finish_compress(&cinfo);
    jpeg_destroy_compress(&cinfo);
    free(rgb);
    XFreePixmap(d, pm);
    if (close_d) XCloseDisplay(d);
    if (!jbuf) { free(jbuf); return 8; }
    *outbuf = jbuf;
    *outlen = jlen;
    return 0;
}

static int grab_jpeg(const char *out, int quality) {
    unsigned char *buf = NULL; unsigned long len = 0;
    int rc = grab_jpeg_mem(NULL, quality, 0, &buf, &len);
    if (rc != 0) return rc;
    FILE *fp = strcmp(out, "-") == 0 ? stdout : fopen(out, "wb");
    if (!fp) { fprintf(stderr, "carview: open %s failed: %s\n", out, strerror(errno)); free(buf); return 6; }
    fwrite(buf, 1, len, fp);
    if (fp != stdout) fclose(fp); else fflush(stdout);
    free(buf);
    return 0;
}

typedef struct { int xmin, xmax, ymin, ymax; } Range;

static int read_range(int fd, int axis, Range *r) {
    struct input_absinfo ai;
    if (ioctl(fd, EVIOCGABS(axis), &ai) < 0) return -1;
    r->xmin = ai.minimum; r->xmax = ai.maximum;
    return 0;
}

static int touch_send(int fd, int type, int code, int value) {
    struct input_event ev;
    memset(&ev, 0, sizeof(ev));
    ev.type = type; ev.code = code; ev.value = value;
    return write(fd, &ev, sizeof(ev)) == (ssize_t)sizeof(ev) ? 0 : -1;
}

static int has_abs(int fd, int axis) {
    unsigned long bits[(ABS_MAX / (8 * sizeof(long))) + 1];
    memset(bits, 0, sizeof(bits));
    if (ioctl(fd, EVIOCGBIT(EV_ABS, sizeof(bits)), bits) < 0) return 0;
    return (bits[axis / (8 * sizeof(long))] >> (axis % (8 * sizeof(long)))) & 1UL;
}

static int has_key(int fd, int code) {
    unsigned long bits[(KEY_MAX / (8 * sizeof(long))) + 1];
    memset(bits, 0, sizeof(bits));
    if (ioctl(fd, EVIOCGBIT(EV_KEY, sizeof(bits)), bits) < 0) return 0;
    return (bits[code / (8 * sizeof(long))] >> (code % (8 * sizeof(long)))) & 1UL;
}

static void axis_range(int fd, int axis, int *mn, int *mx) {
    struct input_absinfo ai;
    *mn = 0; *mx = 0;
    if (has_abs(fd, axis) && ioctl(fd, EVIOCGABS(axis), &ai) == 0 && ai.maximum > ai.minimum) {
        *mn = ai.minimum; *mx = ai.maximum;
    }
}

static int do_touch(const char *dev, int x1, int y1, int x2, int y2, int steps) {
    int fd = open(dev, O_WRONLY);
    if (fd < 0) { fprintf(stderr, "carview: open %s: %s\n", dev, strerror(errno)); return 1; }
    /* 触屏上报量程：优先 MT 坐标，其次单点 ABS_X/ABS_Y，最后按屏幕分辨率 */
    int xmn = 0, xmx = 0, ymn = 0, ymx = 0;
    axis_range(fd, ABS_MT_POSITION_X, &xmn, &xmx);
    axis_range(fd, ABS_MT_POSITION_Y, &ymn, &ymx);
    int ax_mn = 0, ax_mx = 0, ay_mn = 0, ay_mx = 0;
    axis_range(fd, ABS_X, &ax_mn, &ax_mx);
    axis_range(fd, ABS_Y, &ay_mn, &ay_mx);
    int use_mt = (xmx > xmn && ymx > ymn);
    int use_xy = (ax_mx > ax_mn && ay_mx > ay_mn);
    int k_mt = has_abs(fd, ABS_MT_SLOT), k_tid = has_abs(fd, ABS_MT_TRACKING_ID);
    int k_btn = has_key(fd, BTN_TOUCH);
    if (!use_mt && !use_xy) { xmn = 0; xmx = SCR_W - 1; ymn = 0; ymx = SCR_H - 1; use_mt = 1; }
    int steps_n = steps < 1 ? 1 : steps;
    #define MAPX(v) (xmn + (int)((long)(v) * (xmx - xmn) / (SCR_W - 1)))
    #define MAPY(v) (ymn + (int)((long)(v) * (ymx - ymn) / (SCR_H - 1)))
    #define MAPAX(v) (ax_mn + (int)((long)(v) * (ax_mx - ax_mn) / (SCR_W - 1)))
    #define MAPAY(v) (ay_mn + (int)((long)(v) * (ay_mx - ay_mn) / (SCR_H - 1)))
    if (k_mt) touch_send(fd, EV_ABS, ABS_MT_SLOT, 0);
    if (k_tid) touch_send(fd, EV_ABS, ABS_MT_TRACKING_ID, 1);
    if (use_mt) {
        touch_send(fd, EV_ABS, ABS_MT_POSITION_X, MAPX(x1));
        touch_send(fd, EV_ABS, ABS_MT_POSITION_Y, MAPY(y1));
    }
    if (use_xy) {
        touch_send(fd, EV_ABS, ABS_X, MAPAX(x1));
        touch_send(fd, EV_ABS, ABS_Y, MAPAY(y1));
    }
    if (k_btn) touch_send(fd, EV_KEY, BTN_TOUCH, 1);
    touch_send(fd, EV_SYN, SYN_REPORT, 0);
    for (int i = 1; i <= steps_n; ++i) {
        int x = x1 + (x2 - x1) * i / steps_n, y = y1 + (y2 - y1) * i / steps_n;
        usleep(30000);
        if (use_mt) {
            touch_send(fd, EV_ABS, ABS_MT_POSITION_X, MAPX(x));
            touch_send(fd, EV_ABS, ABS_MT_POSITION_Y, MAPY(y));
        }
        if (use_xy) {
            touch_send(fd, EV_ABS, ABS_X, MAPAX(x));
            touch_send(fd, EV_ABS, ABS_Y, MAPAY(y));
        }
        touch_send(fd, EV_SYN, SYN_REPORT, 0);
    }
    usleep(60000);
    if (k_tid) touch_send(fd, EV_ABS, ABS_MT_TRACKING_ID, -1);
    if (k_btn) touch_send(fd, EV_KEY, BTN_TOUCH, 0);
    touch_send(fd, EV_SYN, SYN_REPORT, 0);
    close(fd);
    return 0;
}

static int serve_mode(void) {
    Display *d = XOpenDisplay(NULL);
    char line[512];
    while (fgets(line, sizeof(line), stdin)) {
        if (strncmp(line, "grab", 4) == 0) {
            int q = 50, dw = 1280;
            if (sscanf(line + 4, "%d %d", &q, &dw) < 2) dw = 1280;
            unsigned char *buf = NULL; unsigned long len = 0;
            int rc = grab_jpeg_mem(d, q, dw, &buf, &len);
            unsigned int n = (rc == 0 && buf) ? (unsigned int)len : 0;
            unsigned char hdr[4] = { (unsigned char)(n >> 24), (unsigned char)(n >> 16), (unsigned char)(n >> 8), (unsigned char)n };
            fwrite(hdr, 1, 4, stdout);
            if (n) fwrite(buf, 1, n, stdout);
            fflush(stdout);
            free(buf);
        } else if (strncmp(line, "tap", 3) == 0) {
            int x = 0, y = 0; char dev[128] = "/dev/input/touch";
            if (sscanf(line + 3, "%d %d %127s", &x, &y, dev) >= 2) do_touch(dev, x, y, x, y, 1);
        } else if (strncmp(line, "swipe", 5) == 0) {
            int x1 = 0, y1 = 0, x2 = 0, y2 = 0; char dev[128] = "/dev/input/touch";
            if (sscanf(line + 5, "%d %d %d %d %127s", &x1, &y1, &x2, &y2, dev) >= 4) do_touch(dev, x1, y1, x2, y2, 8);
        } else if (strncmp(line, "quit", 4) == 0) {
            break;
        }
    }
    if (d) XCloseDisplay(d);
    return 0;
}

int main(int argc, char **argv) {
    if (argc < 2) {
        fprintf(stderr, "usage: carview grab <out.jpg|-> [q] | tap x y [dev] | swipe x1 y1 x2 y2 [dev] | info\n");
        return 1;
    }
    if (strcmp(argv[1], "serve") == 0) return serve_mode();
    if (strcmp(argv[1], "grab") == 0) {
        const char *out = argc > 2 ? argv[2] : "-";
        int q = argc > 3 ? atoi(argv[3]) : 72;
        return grab_jpeg(out, q);
    }
    if (strcmp(argv[1], "tap") == 0 && argc >= 4) {
        const char *dev = argc > 4 ? argv[4] : "/dev/input/event2";
        return do_touch(dev, atoi(argv[2]), atoi(argv[3]), atoi(argv[2]), atoi(argv[3]), 1);
    }
    if (strcmp(argv[1], "swipe") == 0 && argc >= 6) {
        const char *dev = argc > 6 ? argv[6] : "/dev/input/event2";
        return do_touch(dev, atoi(argv[2]), atoi(argv[3]), atoi(argv[4]), atoi(argv[5]), 8);
    }
    if (strcmp(argv[1], "info") == 0) {
        Display *d = XOpenDisplay(NULL);
        if (!d) { printf("no display\n"); return 1; }
        Window root = DefaultRootWindow(d), r, p, *kids = NULL; unsigned n = 0;
        XQueryTree(d, root, &r, &p, &kids, &n);
        for (unsigned i = 0; i < n; ++i) {
            XWindowAttributes a; char *nm = NULL;
            XGetWindowAttributes(d, kids[i], &a);
            XFetchName(d, kids[i], &nm);
            printf("win 0x%lx %dx%d+%d+%d map=%d name=%s\n", kids[i], a.width, a.height, a.x, a.y, a.map_state, nm ? nm : "");
            if (nm) XFree(nm);
        }
        const char *dev = argc > 2 ? argv[2] : "/dev/input/event2";
        int fd = open(dev, O_RDONLY | O_NONBLOCK);
        if (fd >= 0) {
            struct input_absinfo ai;
            int axes[] = {ABS_X, ABS_Y, ABS_MT_POSITION_X, ABS_MT_POSITION_Y, ABS_MT_TRACKING_ID, ABS_MT_PRESSURE};
            for (unsigned i = 0; i < sizeof(axes)/sizeof(axes[0]); ++i) {
                if (has_abs(fd, axes[i]) && ioctl(fd, EVIOCGABS(axes[i]), &ai) == 0)
                    printf("dev %s axis %d: min=%d max=%d\n", dev, axes[i], ai.minimum, ai.maximum);
            }
            printf("dev %s key BTN_TOUCH=%d\n", dev, has_key(fd, BTN_TOUCH));
            close(fd);
        } else printf("touch dev %s: %s\n", dev, strerror(errno));
        XCloseDisplay(d);
        return 0;
    }
    fprintf(stderr, "unknown command\n");
    return 1;
}
