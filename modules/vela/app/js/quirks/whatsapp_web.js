// ==UserScript==
// @name         vela quirk whatsapp web
// @include      https://web.whatsapp.com/
// @run-at       document-end
// ==/UserScript==

"use strict";

if (document.querySelector("a[href='https://support.google.com/chrome/answer/95414']")) {
    navigator.serviceWorker.getRegistration().then((registration) => {
        if (registration) {
            registration.unregister();
        }
        document.location.reload();
    });
}
