// ==UserScript==
// @name         vela quirk discord
// @include      https://discord.com/*
// @run-at       document-start
// ==/UserScript==

"use strict";

Object.defineProperty(window, "outerWidth", {
    get() {
        return window.innerWidth;
    },
});
