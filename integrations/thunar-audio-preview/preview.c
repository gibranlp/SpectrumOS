#include <thunarx/thunarx.h>
#include <exo/exo.h>
#include <gio/gio.h>
#include <stdlib.h>

static gchar *hovered;
static gint64 hover_started;
static gboolean attempted;
static GSubprocess *player;
static guint timer;
static gboolean pointer_buttons;
static gulong event_hook;

static void stop_player(void)
{
    if (player) {
        g_subprocess_force_exit(player);
        g_clear_object(&player);
    }
}

static void reset_hover(void)
{
    stop_player();
    g_clear_pointer(&hovered, g_free);
    attempted = FALSE;
}

static gboolean interrupt_preview(GtkWidget *widget, GdkEvent *event, gpointer data)
{
    (void)widget;
    (void)event;
    (void)data;
    stop_player();
    attempted = TRUE;
    return FALSE;
}

static gboolean input_event(GSignalInvocationHint *hint, guint count,
                            const GValue *values, gpointer data)
{
    (void)hint;
    (void)data;
    const GdkEvent *event = count > 1 ? g_value_get_boxed(&values[1]) : NULL;
    if (event && (event->type == GDK_BUTTON_PRESS || event->type == GDK_SCROLL ||
                  event->type == GDK_KEY_PRESS || event->type == GDK_TOUCH_BEGIN))
        interrupt_preview(NULL, NULL, NULL);
    return TRUE;
}

static gboolean audio_name(const gchar *name, const gchar *mime)
{
    if (mime && g_str_has_prefix(mime, "audio/"))
        return TRUE;
    const gchar *extensions[] = {"mp3", "m4a", "wav", "wave", "flac", "ogg", "oga",
        "opus", "aac", "aif", "aiff", "aifc", "wma", "ape", "wv", "mka",
        "alac", "amr", "ac3", "dts", "caf", "au", "snd", "mp2", NULL};
    const gchar *dot = strrchr(name, '.');
    for (guint i = 0; dot && extensions[i]; i++)
        if (g_ascii_strcasecmp(dot + 1, extensions[i]) == 0)
            return TRUE;
    return FALSE;
}

static gchar *audio_at_path(GtkTreeModel *model, GtkTreePath *path)
{
    GtkTreeIter iter;
    if (!path || !model || !gtk_tree_model_get_iter(model, &iter, path))
        return NULL;
    /* La columna del archivo se descubre por su interfaz, no por un índice interno de Thunar. */
    for (gint i = 0; i < gtk_tree_model_get_n_columns(model); i++) {
        if (!g_type_is_a(gtk_tree_model_get_column_type(model, i), THUNARX_TYPE_FILE_INFO))
            continue;
        ThunarxFileInfo *info = NULL;
        gtk_tree_model_get(model, &iter, i, &info, -1);
        if (!info)
            continue;
        gchar *filename = NULL;
        if (!thunarx_file_info_is_directory(info)) {
            gchar *uri = thunarx_file_info_get_uri(info);
            gchar *mime = thunarx_file_info_get_mime_type(info);
            gchar *host = NULL;
            filename = g_filename_from_uri(uri, &host, NULL);
            if ((host && *host && g_ascii_strcasecmp(host, "localhost")) ||
                (filename && !audio_name(filename, mime)))
                g_clear_pointer(&filename, g_free);
            g_free(host);
            g_free(uri);
            g_free(mime);
        }
        g_object_unref(info);
        return filename;
    }
    return NULL;
}

static gchar *pointer_audio(void)
{
    pointer_buttons = FALSE;
    GdkDisplay *display = gdk_display_get_default();
    GdkSeat *seat = display ? gdk_display_get_default_seat(display) : NULL;
    GdkDevice *pointer = seat ? gdk_seat_get_pointer(seat) : NULL;
    gint x, y;
    GdkWindow *under = pointer ? gdk_device_get_window_at_position(pointer, &x, &y) : NULL;
    gpointer owner = NULL;
    if (!under)
        return NULL;
    gdk_window_get_user_data(under, &owner);
    if (!GTK_IS_WIDGET(owner))
        return NULL;
    GtkWidget *view = GTK_WIDGET(owner);
    while (view && !EXO_IS_ICON_VIEW(view) && !GTK_IS_TREE_VIEW(view))
        view = gtk_widget_get_parent(view);
    if (!view || !gtk_widget_is_sensitive(view) || !gtk_widget_get_mapped(view))
        return NULL;
    GtkWidget *top = gtk_widget_get_toplevel(view);
    if (!GTK_IS_WINDOW(top) || !gtk_window_is_active(GTK_WINDOW(top)) ||
        g_strcmp0(G_OBJECT_TYPE_NAME(top), "ThunarWindow") || gtk_grab_get_current())
        return NULL;
    /* Exo recibe coordenadas del widget; usar su ventana desplazada suma el scroll dos veces. */
    GdkWindow *bin = GTK_IS_TREE_VIEW(view)
        ? gtk_tree_view_get_bin_window(GTK_TREE_VIEW(view)) : gtk_widget_get_window(view);
    GdkModifierType modifiers;
    gdk_window_get_device_position(bin, pointer, &x, &y, &modifiers);
    pointer_buttons = (modifiers & (GDK_BUTTON1_MASK | GDK_BUTTON2_MASK | GDK_BUTTON3_MASK)) != 0;
    GtkTreePath *path = NULL;
    GtkTreeModel *model;
    if (EXO_IS_ICON_VIEW(view)) {
        path = exo_icon_view_get_path_at_pos(EXO_ICON_VIEW(view), x, y);
        model = exo_icon_view_get_model(EXO_ICON_VIEW(view));
    } else {
        gtk_tree_view_get_path_at_pos(GTK_TREE_VIEW(view), x, y, &path, NULL, NULL, NULL);
        model = gtk_tree_view_get_model(GTK_TREE_VIEW(view));
    }
    gchar *filename = audio_at_path(model, path);
    if (path)
        gtk_tree_path_free(path);
    return filename;
}

static void player_done(GObject *object, GAsyncResult *result, gpointer data)
{
    (void)data;
    g_subprocess_wait_finish(G_SUBPROCESS(object), result, NULL);
    if (player == G_SUBPROCESS(object))
        g_clear_object(&player);
}

static void update_hover(const gchar *filename, gint64 now)
{
    if (g_strcmp0(filename, hovered)) {
        reset_hover();
        hovered = g_strdup(filename);
        hover_started = now;
    }
    if (!hovered || attempted || now - hover_started < 600 * G_TIME_SPAN_MILLISECOND)
        return;
    attempted = TRUE;
    player = g_subprocess_new(G_SUBPROCESS_FLAGS_STDOUT_SILENCE | G_SUBPROCESS_FLAGS_STDERR_SILENCE,
        NULL, "/usr/bin/ffplay", "-nodisp", "-autoexit", "-loglevel", "quiet",
        "-volume", "60", "-t", "30", "-i", hovered, NULL);
    if (player)
        g_subprocess_wait_async(player, NULL, player_done, NULL);
}

static gboolean tick(gpointer data)
{
    (void)data;
    gchar *filename = pointer_audio();
    update_hover(filename, g_get_monotonic_time());
    if (pointer_buttons)
        interrupt_preview(NULL, NULL, NULL);
    g_free(filename);
    return G_SOURCE_CONTINUE;
}

G_MODULE_EXPORT void thunar_extension_initialize(ThunarxProviderPlugin *plugin)
{
    thunarx_provider_plugin_set_resident(plugin, TRUE);
    atexit(stop_player);
    /* El hook observa la entrada aunque Thunar consuma el evento antes de otros manejadores. */
    event_hook = g_signal_add_emission_hook(g_signal_lookup("event", GTK_TYPE_WIDGET),
                                           0, input_event, NULL, NULL);
    timer = g_timeout_add(100, tick, NULL);
}

G_MODULE_EXPORT void thunar_extension_shutdown(void)
{
    if (timer)
        g_source_remove(timer);
    timer = 0;
    if (event_hook)
        g_signal_remove_emission_hook(g_signal_lookup("event", GTK_TYPE_WIDGET), event_hook);
    event_hook = 0;
    reset_hover();
}

G_MODULE_EXPORT void thunar_extension_list_types(const GType **types, gint *count)
{
    *types = NULL;
    *count = 0;
}
