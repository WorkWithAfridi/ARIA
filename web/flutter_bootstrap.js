{{flutter_js}}
{{flutter_build_config}}

// `ariaBase` is where this version's files are (web/index.html): empty for a
// plain build, `v/<hash>/` once tool/package_web.py has packed it. The address
// is absolute because package_info_plus cannot read version.json from a
// relative one. Flutter's own service worker is deprecated and left out.
const ariaBase = new URL(window.ariaBase || '.', document.baseURI).href;
_flutter.loader.load({
  config: { assetBase: ariaBase, entrypointBaseUrl: ariaBase },
});
