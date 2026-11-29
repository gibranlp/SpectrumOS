#include <thunarx/thunarx.h>
#include <exo/exo.h>

static GdkWindow *viewport;
static GdkWindow *content;
static gint pointer_x, pointer_y;
static GtkAdjustment *horizontal, *vertical;

static GdkWindow *mock_window_at_position(GdkDevice *device, gint *x, gint *y)
{
    (void)device;
    *x = pointer_x + gtk_adjustment_get_value(horizontal);
    *y = pointer_y + gtk_adjustment_get_value(vertical);
    return content;
}

static GdkWindow *mock_device_position(GdkWindow *window, GdkDevice *device,
                                     gint *x, gint *y, GdkModifierType *mask)
{
    (void)device;
    *x = pointer_x;
    *y = pointer_y;
    if (window == content) {
        *x += gtk_adjustment_get_value(horizontal);
        *y += gtk_adjustment_get_value(vertical);
    }
    *mask = 0;
    return content;
}

static gboolean mock_window_active(GtkWindow *window)
{
    (void)window;
    return TRUE;
}

#define gdk_device_get_window_at_position mock_window_at_position
#define gdk_window_get_device_position mock_device_position
#define gtk_window_is_active mock_window_active
#include "../integrations/thunar-audio-preview/preview.c"

typedef struct { GtkWindow parent; } ThunarWindow;
typedef struct { GtkWindowClass parent; } ThunarWindowClass;
G_DEFINE_TYPE(ThunarWindow, thunar_window, GTK_TYPE_WINDOW)
static void thunar_window_init(ThunarWindow *self) { (void)self; }
static void thunar_window_class_init(ThunarWindowClass *klass) { (void)klass; }

typedef struct { GObject parent; guint index; } AudioFile;
typedef struct { GObjectClass parent; } AudioFileClass;
static void audio_file_iface_init(ThunarxFileInfoIface *iface);
G_DEFINE_TYPE_WITH_CODE(AudioFile, audio_file, G_TYPE_OBJECT,
    G_IMPLEMENT_INTERFACE(THUNARX_TYPE_FILE_INFO, audio_file_iface_init))
static void audio_file_init(AudioFile *self) { (void)self; }
static void audio_file_class_init(AudioFileClass *klass) { (void)klass; }
static gchar *file_uri(ThunarxFileInfo *info)
{
    return g_strdup_printf("file:///tmp/audio-scroll-%03u.wav", ((AudioFile *)info)->index);
}
static gchar *file_mime(ThunarxFileInfo *info) { (void)info; return g_strdup("audio/x-wav"); }
static gboolean file_directory(ThunarxFileInfo *info) { (void)info; return FALSE; }
static void audio_file_iface_init(ThunarxFileInfoIface *iface)
{
    iface->get_uri = file_uri;
    iface->get_mime_type = file_mime;
    iface->is_directory = file_directory;
}

static void drain_layout(void)
{
    for (guint i = 0; i < 30; i++) {
        while (gtk_events_pending())
            gtk_main_iteration();
        g_usleep(1000);
    }
}

int main(int argc, char **argv)
{
    gtk_init(&argc, &argv);
    GtkWidget *window = g_object_new(thunar_window_get_type(), NULL);
    GtkWidget *scroll = gtk_scrolled_window_new(NULL, NULL);
    GtkListStore *store = gtk_list_store_new(2, audio_file_get_type(), G_TYPE_STRING);
    for (guint i = 0; i < 300; i++) {
        AudioFile *file = g_object_new(audio_file_get_type(), NULL);
        file->index = i;
        GtkTreeIter iter;
        gchar *label = g_strdup_printf("audio-%03u.wav", i);
        gtk_list_store_insert_with_values(store, &iter, -1, 0, file, 1, label, -1);
        g_object_unref(file);
        g_free(label);
    }
    GtkWidget *view = exo_icon_view_new_with_model(GTK_TREE_MODEL(store));
    GtkCellRenderer *renderer = gtk_cell_renderer_text_new();
    gtk_cell_layout_pack_start(GTK_CELL_LAYOUT(view), renderer, TRUE);
    gtk_cell_layout_add_attribute(GTK_CELL_LAYOUT(view), renderer, "text", 1);
    gtk_container_add(GTK_CONTAINER(scroll), view);
    gtk_container_add(GTK_CONTAINER(window), scroll);
    gtk_window_set_default_size(GTK_WINDOW(window), 600, 400);
    gtk_widget_show_all(window);
    drain_layout();
    viewport = gtk_widget_get_window(view);
    GList *children = gdk_window_get_children(viewport);
    g_assert_nonnull(children);
    content = children->data;
    g_list_free(children);
    horizontal = gtk_scrolled_window_get_hadjustment(GTK_SCROLLED_WINDOW(scroll));
    vertical = gtk_scrolled_window_get_vadjustment(GTK_SCROLLED_WINDOW(scroll));
    for (guint pass = 0; pass < 30; pass++) {
        gtk_adjustment_set_value(vertical, (pass % 6) * 250);
        drain_layout();
        GtkTreePath *expected_path = NULL;
        for (pointer_y = 10; pointer_y < 150 && !expected_path; pointer_y += 10)
            for (pointer_x = 10; pointer_x < 150 && !expected_path; pointer_x += 10)
                expected_path = exo_icon_view_get_path_at_pos(EXO_ICON_VIEW(view), pointer_x, pointer_y);
        pointer_x -= 10;
        pointer_y -= 10;
        g_assert_nonnull(expected_path);
        gchar *expected = audio_at_path(GTK_TREE_MODEL(store), expected_path);
        gchar *actual = pointer_audio();
        g_assert_cmpstr(actual, ==, expected);
        gtk_tree_path_free(expected_path);
        g_free(expected);
        g_free(actual);
    }
    g_print("30 scroll and hover lookups passed\n");
    gtk_widget_destroy(window);
    g_object_unref(store);
    return 0;
}
