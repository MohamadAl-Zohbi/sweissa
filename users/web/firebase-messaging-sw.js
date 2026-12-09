// Push notifications when the Sweissa app is closed or in the background.
// The message text is written by the server (Edge Function send-push) in
// the language of this device; Firebase shows it and opens the app when it
// is tapped. Settings: firebase-config.js (empty = nothing happens).
importScripts("firebase-config.js");

if (self.FIREBASE_CONFIG && self.FIREBASE_CONFIG.apiKey) {
  // keep the same version as the Flutter Firebase packages (firebase_core_web)
  importScripts("https://www.gstatic.com/firebasejs/13.3.0/firebase-app-compat.js");
  importScripts("https://www.gstatic.com/firebasejs/13.3.0/firebase-messaging-compat.js");
  firebase.initializeApp(self.FIREBASE_CONFIG);
  firebase.messaging();
}
