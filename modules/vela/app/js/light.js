(function (light) {
    "use strict";

    const root = document.documentElement;
    if (!root) {
        return;
    }
    if (light) {
        root.style.setProperty("color-scheme", "light", "important");
        root.dataset.velaLight = "";
    } else if ("velaLight" in root.dataset) {
        root.style.removeProperty("color-scheme");
        delete root.dataset.velaLight;
    }
});
