{{flutter_js}}
{{flutter_build_config}}

// The app calls this after it draws its first screen (lib/core/page_ready.dart), so the loading
// screen in index.html stays until there is something to see. A file, not inline code, because
// the Content-Security-Policy allows scripts from this site only.
window.intakeQueueReady = function () {
  const loading = document.getElementById('loading');
  if (!loading) return;
  loading.classList.add('done');
  setTimeout(function () { loading.remove(); }, 250);
};

// A plain path such as /display (typed, or printed on a poster) becomes /#/display, where the app's pages are.
// web/_redirects makes Netlify serve this page for such paths. The site root, where log in links return, is untouched.
if (location.pathname.length > 1 && !/\.html$/.test(location.pathname) && !location.hash) {
  history.replaceState(null, '', '/#' + location.pathname.replace(/\/+$/, '') + location.search);
}

_flutter.loader.load();
