(function () {
    "use strict";

    if (typeof Readability === "undefined") {
        return null;
    }
    const article = new Readability(document.cloneNode(true)).parse();
    if (!article || !article.content) {
        return null;
    }
    return {
        title: article.title || document.title,
        byline: article.byline || "",
        site: article.siteName || location.hostname,
        content: article.content,
        url: location.href,
        length: article.length || 0,
    };
});
