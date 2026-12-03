/* Taoci GNU/Linux theme loader for GTK3 apps (Taoci Files).
 * Loads taoci-light.css / taoci-dark.css from TAOCI_THEME_DIR (compile-time) and follows
 * org.gnome.desktop.interface color-scheme (what glaze-colour-scheme sets) live.
 * Licence: GPL-2.0-or-later, same as the host application. */
#include <gtk/gtk.h>
#include <string.h>

static GtkCssProvider *taoci_provider = NULL;
static GSettings *taoci_gsettings = NULL;

static gboolean
taoci_theme_is_dark (void)
{
  gboolean dark = FALSE;
  const gchar *force = g_getenv ("TAOCI_SCHEME");
  if (force != NULL) return g_strcmp0 (force, "dark") == 0;
  if (taoci_gsettings != NULL)
    {
      gchar *s = g_settings_get_string (taoci_gsettings, "color-scheme");
      dark = g_strcmp0 (s, "prefer-dark") == 0;
      g_free (s);
    }
  return dark;
}

static void
taoci_theme_apply (void)
{
  const gchar *dir = g_getenv ("TAOCI_THEME_DIR");
  gchar *path;
  gboolean dark = taoci_theme_is_dark ();
  GtkSettings *settings = gtk_settings_get_default ();

  if (dir == NULL) dir = TAOCI_THEME_DIR;
  path = g_build_filename (dir, dark ? "taoci-dark.css" : "taoci-light.css", NULL);
  g_object_set (settings, "gtk-application-prefer-dark-theme", dark, NULL);
  if (!gtk_css_provider_load_from_path (taoci_provider, path, NULL))
    g_warning ("Taoci theme: cannot load %s", path);
  g_free (path);
}

static void
taoci_theme_changed (GSettings *s, const gchar *key, gpointer data)
{
  taoci_theme_apply ();
}

void
taoci_theme_init (void)
{
  GSettingsSchemaSource *src = g_settings_schema_source_get_default ();
  GtkSettings *settings = gtk_settings_get_default ();
  GdkScreen *screen = gdk_screen_get_default ();

  if (screen == NULL) return;
  g_object_set (settings, "gtk-icon-theme-name", "Taoci", "gtk-font-name", "Inter 10", NULL);
  if (src != NULL && g_settings_schema_source_lookup (src, "org.gnome.desktop.interface", TRUE) != NULL)
    {
      taoci_gsettings = g_settings_new ("org.gnome.desktop.interface");
      g_signal_connect (taoci_gsettings, "changed::color-scheme", G_CALLBACK (taoci_theme_changed), NULL);
    }
  taoci_provider = gtk_css_provider_new ();
  gtk_style_context_add_provider_for_screen (screen, GTK_STYLE_PROVIDER (taoci_provider), GTK_STYLE_PROVIDER_PRIORITY_USER);
  taoci_theme_apply ();
}
