// ==UserScript==
// @name         vela quirk youtube
// @include      https://www.youtube.com/*
// @include      https://m.youtube.com/*
// @run-at       document-start
// ==/UserScript==

"use strict";

(() => {
    const walled = (status) =>
        !!(status && status.errorScreen && status.errorScreen.enforcementMessageViewModel);

    const guarded = new WeakSet();

    const guard = (response) => {
        if (!response || typeof response !== "object" || guarded.has(response)) {
            return;
        }
        if (walled(response.playabilityStatus) && response.streamingData) {
            response.playabilityStatus = { status: "OK", playableInEmbed: true };
        }
        const renderers = response.auxiliaryUi && response.auxiliaryUi.messageRenderers;
        if (!renderers || !renderers.bkaEnforcementMessageViewModel) {
            return;
        }
        guarded.add(response);
        let status = response.playabilityStatus;
        let details = response.videoDetails;
        Object.defineProperty(response, "playabilityStatus", {
            configurable: true,
            enumerable: true,
            get: () => status,
            set: (value) => {
                if (!walled(value)) {
                    status = value;
                }
            },
        });
        Object.defineProperty(response, "videoDetails", {
            configurable: true,
            enumerable: true,
            get: () => details,
            set: (value) => {
                if (value !== undefined) {
                    details = value;
                }
            },
        });
    };

    const scan = (value) => {
        if (!value || typeof value !== "object") {
            return value;
        }
        for (const item of Array.isArray(value) ? value : [value]) {
            if (item && typeof item === "object") {
                guard(item);
                guard(item.playerResponse);
            }
        }
        return value;
    };

    const parse = JSON.parse;
    JSON.parse = function (...args) {
        return scan(parse.apply(this, args));
    };

    const json = Response.prototype.json;
    Response.prototype.json = function (...args) {
        return json.apply(this, args).then(scan);
    };

    const previous = Object.getOwnPropertyDescriptor(window, "ytInitialPlayerResponse");
    let current = previous && "value" in previous ? previous.value : undefined;
    Object.defineProperty(window, "ytInitialPlayerResponse", {
        configurable: true,
        get() {
            return previous && previous.get ? previous.get() : current;
        },
        set(value) {
            if (previous && previous.set) {
                previous.set(value);
            }
            current = scan(value);
        },
    });
})();
