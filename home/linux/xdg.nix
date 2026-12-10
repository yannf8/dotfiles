# Default apps (~/.config/mimeapps.list). HM also writes the same file to
# ~/.local/share/applications, the old location some apps still read.
let
  browser = "org.mozilla.firefox.desktop";
in
{
  xdg.mimeApps = {
    enable = true;
    defaultApplications = {
      "text/html" = browser;
      "x-scheme-handler/http" = browser;
      "x-scheme-handler/https" = browser;
      "x-scheme-handler/about" = browser;
      "x-scheme-handler/unknown" = browser;
      "x-scheme-handler/claude-cli" = "claude-code-url-handler.desktop";
      "x-scheme-handler/stirlingpdf" = "Stirling-PDF-handler.desktop";
      "application/pdf" = "okularApplication_pdf.desktop";
    };
  };

  # KDE, Firefox and app installers rewrite mimeapps.list in place of the
  # link (e.g. on "set as default"), and the next rebuild would then stop
  # with "would be clobbered". This config owns the file, so replace it.
  xdg.configFile."mimeapps.list".force = true;
  xdg.dataFile."applications/mimeapps.list".force = true;
}
