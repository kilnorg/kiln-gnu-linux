/* Taoci GNU/Linux theme loader for libadwaita (GTK4) apps.
 * Loads taoci-light.css / taoci-dark.css from TAOCI_THEME_DIR following AdwStyleManager's dark state
 * (which tracks org.gnome.desktop.interface color-scheme, i.e. what glaze-colour-scheme sets). */
#include <adwaita.h>

static GtkCssProvider *taoci_provider = NULL;

static void
taoci_theme_apply (void)
{
  const gchar *dir = g_getenv ("TAOCI_THEME_DIR");
  const gchar *force = g_getenv ("TAOCI_SCHEME");
  gboolean dark;
  gchar *path;

  if (dir == NULL) dir = TAOCI_THEME_DIR;
  if (force != NULL)
    dark = g_strcmp0 (force, "dark") == 0;
  else
    dark = adw_style_manager_get_dark (adw_style_manager_get_default ());
  path = g_build_filename (dir, dark ? "taoci-dark.css" : "taoci-light.css", NULL);
  gtk_css_provider_load_from_path (taoci_provider, path);
  g_free (path);
}

static void
taoci_theme_dark_changed (GObject *obj, GParamSpec *pspec, gpointer data)
{
  taoci_theme_apply ();
}

static gboolean
taoci_force_scheme (gpointer data)
{
  const gchar *force = g_getenv ("TAOCI_SCHEME");
  adw_style_manager_set_color_scheme (adw_style_manager_get_default (),
                                      g_strcmp0 (force, "dark") == 0 ? ADW_COLOR_SCHEME_FORCE_DARK : ADW_COLOR_SCHEME_FORCE_LIGHT);
  return G_SOURCE_REMOVE;   /* test aid only; apps that bind the scheme to their own setting (Taoci Text) ignore it */
}

void
taoci_theme_init (void)
{
  GdkDisplay *display = gdk_display_get_default ();
  const gchar *force = g_getenv ("TAOCI_SCHEME");

  if (display == NULL) return;
  if (force != NULL)
    g_timeout_add (500, taoci_force_scheme, NULL);   /* after the app applied its own setting */
  g_object_set (gtk_settings_get_for_display (display), "gtk-icon-theme-name", "Taoci", "gtk-font-name", "Inter 10", NULL);
  taoci_provider = gtk_css_provider_new ();
  gtk_style_context_add_provider_for_display (display, GTK_STYLE_PROVIDER (taoci_provider), GTK_STYLE_PROVIDER_PRIORITY_USER);
  g_signal_connect (adw_style_manager_get_default (), "notify::dark", G_CALLBACK (taoci_theme_dark_changed), NULL);
  taoci_theme_apply ();
}
