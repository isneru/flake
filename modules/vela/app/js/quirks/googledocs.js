// ==UserScript==
// @name         vela quirk googledocs
// @include      https://docs.google.com/*
// @run-at       document-start
// ==/UserScript==

"use strict";

Object.defineProperty(navigator, "userAgent", {
    get() {
        return "Mozilla/5.0 (X11; Linux x86_64; rv:88.0) Gecko/20100101 Firefox/88.0";
    },
});
