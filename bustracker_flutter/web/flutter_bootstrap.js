{{flutter_js}}
{{flutter_build_config}}

// A release build loads this file as flutter_bootstrap.js?v=<tag> (the
// release workflow stamps index.html). The app's code is then loaded with
// the same stamp, so a revalidated index.html can only start its own
// build, whatever a browser or CDN has kept under the plain name. A local
// build has no stamp and loads main.dart.js as it is.
(() => {
  const script = document.currentScript;
  const version = script && new URL(script.src).searchParams.get('v');
  if (!version) return;
  for (const build of _flutter.buildConfig.builds) {
    if (build.compileTarget === 'dart2js') {
      build.mainJsPath =
          `${build.mainJsPath ?? 'main.dart.js'}?v=${encodeURIComponent(version)}`;
    }
  }
})();

// Loads the app without Flutter's service worker, which is deprecated and
// would keep serving an old build after a deploy. Caddy decides caching
// instead: every file is revalidated, so a new release shows on the next load.
_flutter.loader.load();
