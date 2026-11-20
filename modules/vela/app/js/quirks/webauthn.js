// ==UserScript==
// @name         vela quirk webauthn
// @match        *://*/*
// @run-at       document-start
// ==/UserScript==

"use strict";

if (window.CredentialsContainer) {
    for (const name of ["get", "create"]) {
        const original = CredentialsContainer.prototype[name];
        CredentialsContainer.prototype[name] = function (options) {
            if (options && options.publicKey && options.mediation !== "conditional")
                return Promise.reject(new DOMException("The operation either timed out or was not allowed.", "NotAllowedError"));
            return original.call(this, options);
        };
    }
}
