// Chrome and Edge offer installing the app through `beforeinstallprompt`,
// which often fires before Flutter has started. Keep the event here for the
// app's install card to use, and stop the browser's own mini-infobar, since
// the card replaces it. `appinstalled` says installing finished.
window.busTrackerInstall = { prompt: null, installed: false };
window.addEventListener('beforeinstallprompt', function (event) {
  event.preventDefault();
  window.busTrackerInstall.prompt = event;
  window.dispatchEvent(new Event('bustracker-install-ready'));
});
window.addEventListener('appinstalled', function () {
  window.busTrackerInstall.prompt = null;
  window.busTrackerInstall.installed = true;
  window.dispatchEvent(new Event('bustracker-installed'));
});
