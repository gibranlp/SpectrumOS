#include "../integrations/thunar-audio-preview/preview.c"
#include <glib/gstdio.h>

static gchar *fixture;

static void drain(void)
{
    while (g_main_context_iteration(NULL, FALSE)) {}
}

static void test_formats(void)
{
    g_assert_true(audio_name("sample.MP3", "application/octet-stream"));
    g_assert_true(audio_name("sample.m4a", NULL));
    g_assert_true(audio_name("sample.wav", NULL));
    g_assert_true(audio_name("sample.unknown", "audio/x-test"));
    g_assert_true(audio_name("sample.flac", NULL));
    g_assert_false(audio_name("sample.mp4", "video/mp4"));
    g_assert_false(audio_name("sample.txt", "text/plain"));
    g_assert_false(audio_name("playlist.m3u", "audio-playlist"));
}

static void test_hover_lifecycle(void)
{
    gint64 now = g_get_monotonic_time();
    update_hover(fixture, now);
    g_assert_null(player);
    update_hover(fixture, now + 599 * G_TIME_SPAN_MILLISECOND);
    g_assert_null(player);
    update_hover(fixture, now + 600 * G_TIME_SPAN_MILLISECOND);
    g_assert_nonnull(player);
    GSubprocess *first = g_object_ref(player);
    update_hover(fixture, now + G_TIME_SPAN_SECOND);
    g_assert_true(first == player);
    update_hover(NULL, now + 2 * G_TIME_SPAN_SECOND);
    g_assert_null(player);
    g_assert_true(g_subprocess_wait(first, NULL, NULL));
    g_object_unref(first);
    drain();
    g_assert_null(hovered);
    g_assert_false(attempted);
}

static void test_click_and_replay(void)
{
    gint64 now = g_get_monotonic_time();
    update_hover(fixture, now);
    update_hover(fixture, now + G_TIME_SPAN_SECOND);
    g_assert_nonnull(player);
    g_assert_false(interrupt_preview(NULL, NULL, NULL));
    g_assert_null(player);
    update_hover(fixture, now + 2 * G_TIME_SPAN_SECOND);
    g_assert_null(player);
    update_hover(NULL, now + 3 * G_TIME_SPAN_SECOND);
    update_hover(fixture, now + 4 * G_TIME_SPAN_SECOND);
    update_hover(fixture, now + 5 * G_TIME_SPAN_SECOND);
    g_assert_nonnull(player);
    reset_hover();
    drain();
}

static void test_natural_completion(void)
{
    gint64 now = g_get_monotonic_time();
    update_hover(fixture, now);
    update_hover(fixture, now + G_TIME_SPAN_SECOND);
    g_assert_nonnull(player);
    GSubprocess *process = g_object_ref(player);
    g_assert_true(g_subprocess_wait(process, NULL, NULL));
    g_assert_true(g_subprocess_get_successful(process));
    while (player)
        g_main_context_iteration(NULL, TRUE);
    update_hover(fixture, now + 10 * G_TIME_SPAN_SECOND);
    g_assert_null(player);
    g_assert_true(attempted);
    g_object_unref(process);
    reset_hover();
}

static void test_switch_during_completion(void)
{
    gint64 now = g_get_monotonic_time();
    update_hover(fixture, now);
    update_hover(fixture, now + G_TIME_SPAN_SECOND);
    GSubprocess *first = g_object_ref(player);
    gchar *other = g_strconcat(fixture, ".wav", NULL);
    update_hover(other, now + 2 * G_TIME_SPAN_SECOND);
    g_assert_null(player);
    update_hover(fixture, now + 3 * G_TIME_SPAN_SECOND);
    update_hover(fixture, now + 4 * G_TIME_SPAN_SECOND);
    GSubprocess *second = player;
    g_assert_nonnull(second);
    g_assert_true(g_subprocess_wait(first, NULL, NULL));
    drain();
    g_assert_true(player == second);
    g_object_unref(first);
    g_free(other);
    reset_hover();
    drain();
}

static void test_repeated_hovers(void)
{
    gint64 now = g_get_monotonic_time();
    for (guint i = 0; i < 50; i++) {
        update_hover(fixture, now);
        update_hover(fixture, now + G_TIME_SPAN_SECOND);
        g_assert_nonnull(player);
        GSubprocess *process = g_object_ref(player);
        update_hover(NULL, now + 2 * G_TIME_SPAN_SECOND);
        g_assert_null(player);
        g_assert_true(g_subprocess_wait(process, NULL, NULL));
        g_object_unref(process);
        drain();
        g_assert_false(attempted);
        now += 3 * G_TIME_SPAN_SECOND;
    }
}

int main(int argc, char **argv)
{
    g_test_init(&argc, &argv, NULL);
    g_setenv("SDL_AUDIODRIVER", "dummy", TRUE);
    gchar *dir = g_dir_make_tmp("spectrum-audio-test-XXXXXX", NULL);
    g_assert_nonnull(dir);
    fixture = g_build_filename(dir, "audio ' $ test.wav", NULL);
    const guint size = 16000;
    gchar *wav = g_malloc0(44 + size);
    memcpy(wav, "RIFF", 4);
    guint32 value = GUINT32_TO_LE(36 + size);
    memcpy(wav + 4, &value, 4);
    memcpy(wav + 8, "WAVEfmt ", 8);
    value = GUINT32_TO_LE(16);
    memcpy(wav + 16, &value, 4);
    wav[20] = 1;
    wav[22] = 1;
    value = GUINT32_TO_LE(8000);
    memcpy(wav + 24, &value, 4);
    value = GUINT32_TO_LE(16000);
    memcpy(wav + 28, &value, 4);
    wav[32] = 2;
    wav[34] = 16;
    memcpy(wav + 36, "data", 4);
    value = GUINT32_TO_LE(size);
    memcpy(wav + 40, &value, 4);
    g_assert_true(g_file_set_contents(fixture, wav, 44 + size, NULL));
    g_free(wav);
    g_test_add_func("/audio/formats", test_formats);
    g_test_add_func("/audio/hover-lifecycle", test_hover_lifecycle);
    g_test_add_func("/audio/click-and-replay", test_click_and_replay);
    g_test_add_func("/audio/natural-completion", test_natural_completion);
    g_test_add_func("/audio/switch-during-completion", test_switch_during_completion);
    g_test_add_func("/audio/repeated-hovers", test_repeated_hovers);
    gint result = g_test_run();
    g_remove(fixture);
    g_rmdir(dir);
    g_free(fixture);
    g_free(dir);
    return result;
}
