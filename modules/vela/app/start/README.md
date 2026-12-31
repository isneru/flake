# Start page

The new tab page is plain HTML, CSS and JavaScript. Saving any file here reloads it.

- `index.html` is the page: which modules it has and in what order. `phone.html` is the same for
  the phone, which uses these modules too.
- `style.css` is the layout and the shared look.
- `modules/<name>.html` is one module, placed with `<div module="<name>"></div>`.

Shipped but not on the desktop page: `closed` (recently closed tabs), `bookmarks` and `links`.

## A module

```html
<style>
  li { color: var(--number); }
</style>

<h2>Todo</h2>
<ul></ul>

<script>
  await vela.live(async () => {
    const lines = (await vela.text("~/todo.md")).trim().split("\n");
    root.querySelector("ul").innerHTML = html`${lines.map(line => html`<li>${line}</li>`)}`;
  }, 60);
</script>
```

- The style applies to this module only. `:scope` is the module's own div.
- `root` is that div, so `root.getAttribute("count")` reads `<div module="todo" count="5">`.
- `` html`...` `` builds markup and escapes every value put into it.
- If a module fails, its error shows in its place and the others carry on.

## Data

| Call | Gives |
| --- | --- |
| `vela.text(source, options)` | A local file or a web address, as text |
| `vela.json(source, options)` | The same, parsed as JSON |
| `vela.data(name, count)` | `deadlines`, `sites`, `quickmarks`, `bookmarks` or `closed` |
| `vela.live(draw, seconds)` | Runs `draw` now, when the tab is shown again, and every `seconds` |
| `vela.icon(url)`, `vela.shot(url)` | A site's icon as markup, and the address of its preview |
| `vela.private`, `vela.phone` | Whether this is a private window, or the phone |

`options` takes `method`, `headers` and `body`. Web requests go through Vela, so any API works and
no cookies are sent:

```js
const ids = await vela.json("https://hacker-news.firebaseio.com/v0/topstories.json");
```

A file or a site can be read only if its path or address is written out in one of these files.
That way, text from an API can never make the page read something you did not ask for.

On the phone, a local file is the copy from the last sync with the PC, up to 1 MB. The path has to be
one whole string, like `"~/todo.md"`, or the sync does not find it.

This folder is in a public repository. Keep an API key in a file outside it and read it with
`vela.text`.

## Links

A normal link opens in the tab. These do something in Vela: `/do/search`, `/do/deadlines` and
`/do/reopen/<at>`.

On the phone, holding an element with `data-remove` offers to remove what it names:
`quickmark:<name>`, `bookmark:<url>` or `closed:<at>`.

## Colours and sizes

`--bg` `--bgDim` `--bgAlt` `--edge` `--fg` `--fgDim` `--fgMuted` `--accent` `--error` `--warning`
`--success` `--number` `--named` `--kind` `--time`, `--sans` `--mono`, `--size` `--small` `--tiny`.
