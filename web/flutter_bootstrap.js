{{flutter_js}}
{{flutter_build_config}}

// AuTrade bundles its own fonts (Montserrat, Heebo, Noto Sans Arabic and
// Noto Sans SC). Point the engine's fallback-font lookup at this site so a
// missing glyph never makes the browser contact a third-party font server.
_flutter.loader.load({
  config: {
    fontFallbackBaseUrl: "/fonts/fallback/",
  },
  serviceWorkerSettings: {
    serviceWorkerVersion: {{flutter_service_worker_version}},
  },
});
