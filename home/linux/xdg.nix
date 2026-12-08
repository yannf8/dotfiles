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
}
