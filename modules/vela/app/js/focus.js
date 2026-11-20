(function () {
    "use strict";

    let el = document.activeElement;
    while (el && el.shadowRoot && el.shadowRoot.activeElement) {
        el = el.shadowRoot.activeElement;
    }
    if (!el || el === document.body) {
        return document.designMode === "on" ? "edit" : "none";
    }
    if (el.tagName === "IFRAME" || el.tagName === "FRAME") {
        try {
            const inner = el.contentDocument && el.contentDocument.activeElement;
            if (inner && (inner.isContentEditable || /^(TEXTAREA|INPUT|SELECT)$/.test(inner.tagName))) {
                return "edit";
            }
        } catch (e) {
            return "frame";
        }
        return "frame";
    }
    if (el.isContentEditable || el.getAttribute("role") === "textbox" || el.tagName === "TEXTAREA" || el.tagName === "SELECT") {
        return "edit";
    }
    if (el.tagName === "INPUT") {
        const type = (el.type || "").toLowerCase();
        return ["button", "checkbox", "radio", "submit", "reset", "image", "file", "color", "range", "hidden"].includes(type) ? "none" : "edit";
    }
    return "none";
});
