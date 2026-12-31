(function () {
    "use strict";

    const Fn = (async () => {}).constructor;
    const isPrivate = new URLSearchParams(location.search).has("private");
    const sources = window.modules;
    const phone = Boolean(window.phone);
    delete window.modules;

    class Html extends String {}

    const escape = v => String(v).replace(/[&<>"']/g, c => `&#${c.charCodeAt(0)};`);
    const inner = v => (v instanceof Html ? String(v) : Array.isArray(v) ? v.map(inner).join("") : v === null || v === undefined || v === false ? "" : escape(v));
    const html = (parts, ...values) => new Html(parts.reduce((out, part, i) => out + inner(values[i - 1]) + part));

    async function ask(what, query) {
        const response = await fetch(`/~${what}?` + new URLSearchParams(query));
        const answer = await response.json();
        if (answer.error !== undefined) {
            throw new Error(answer.error);
        }
        return answer.value;
    }

    const text = (source, options = {}) => (/^https?:/.test(source) ? ask("fetch", { url: source, options: JSON.stringify(options) }) : ask("file", { path: source }));

    const base = {
        private: isPrivate,
        phone,
        text,
        json: async (source, options) => JSON.parse(await text(source, options)),
        data: async (name, count = "") => (isPrivate && (name === "sites" || name === "closed") ? [] : ask("data", { name, count })),
        shot: url => `/~shot?` + new URLSearchParams({ url }),
        icon: url => html`<span class="icon"><img src="/~icon?${new URLSearchParams({ url })}" alt="" onload="this.parentNode.classList.add('on')" onerror="this.remove()">${url.replace(/^[a-z]+:\/*(www\.)?/i, "").charAt(0).toUpperCase()}</span>`,
    };

    const fail = (root, error) => {
        root.hidden = false;
        root.dataset.error = `${root.getAttribute("module")}: ${error.message || error}`;
        console.error(error);
    };

    function helpers(root) {
        return {
            ...base,
            async live(draw, seconds) {
                const run = async () => {
                    try {
                        await draw();
                        delete root.dataset.error;
                    } catch (error) {
                        fail(root, error);
                    }
                };
                if (seconds) {
                    setInterval(() => document.hidden || run(), seconds * 1000);
                }
                document.addEventListener("visibilitychange", () => document.hidden || run());
                await run();
            },
        };
    }

    const styled = new Set();

    async function mount(root) {
        const name = root.getAttribute("module");
        try {
            if (!(name in sources)) {
                throw new Error(`there is no modules/${name}.html`);
            }
            const template = document.createElement("template");
            template.innerHTML = sources[name];
            for (const style of template.content.querySelectorAll("style")) {
                style.remove();
                if (!styled.has(name)) {
                    style.textContent = `@scope ([module="${CSS.escape(name)}"]) {${style.textContent}}`;
                    document.head.append(style);
                }
            }
            styled.add(name);
            const scripts = [...template.content.querySelectorAll("script")];
            scripts.forEach(script => script.remove());
            root.append(template.content);
            for (const script of scripts) {
                if (script.src) {
                    const loaded = document.createElement("script");
                    loaded.src = script.getAttribute("src");
                    await new Promise((resolve, reject) => {
                        loaded.onload = resolve;
                        loaded.onerror = () => reject(new Error(`${loaded.src} did not load`));
                        document.head.append(loaded);
                    });
                } else {
                    await new Fn("root", "vela", "html", `${script.textContent}\n//# sourceURL=${name}.html`)(root, helpers(root), html);
                }
            }
        } catch (error) {
            fail(root, error);
        }
    }

    document.documentElement.style.opacity = 0;
    addEventListener("DOMContentLoaded", async () => {
        const mounted = [...document.querySelectorAll("[module]")].map(mount);
        await Promise.race([Promise.all(mounted), new Promise(done => setTimeout(done, 150))]);
        document.documentElement.style.opacity = "";
    });
})();
