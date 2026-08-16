{{flutter_js}}
{{flutter_build_config}}

const isLocalhost =
  window.location.hostname === '127.0.0.1' ||
  window.location.hostname === 'localhost';

if (isLocalhost) {
  const cacheVersion = Date.now().toString();
  for (const build of _flutter.buildConfig.builds) {
    if (build.mainJsPath) {
      build.mainJsPath = `${build.mainJsPath}?v=${cacheVersion}`;
    }
  }
}

_flutter.loader.load();
