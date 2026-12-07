# Default apps (~/.config/mimeapps.list). HM also writes the same file to
# ~/.local/share/applications, the old location some apps still read.
let
  brave = "brave-browser.desktop";
in
{
  xdg.mimeApps = {
    enable = true;
    defaultApplications = {
      "text/html" = brave;
      "x-scheme-handler/http" = brave;
      "x-scheme-handler/https" = brave;
      "x-scheme-handler/about" = brave;
      "x-scheme-handler/unknown" = brave;
      "x-scheme-handler/claude-cli" = "claude-code-url-handler.desktop";
      "x-scheme-handler/stirlingpdf" = "Stirling-PDF-handler.desktop";
      "application/pdf" = "okularApplication_pdf.desktop";
    };
  };
}
