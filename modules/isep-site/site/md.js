export const md = markdownit({
  html: false,
  linkify: true,
  breaks: true,
  highlight: (code, lang) =>
    hljs.getLanguage(lang) ? hljs.highlight(code, { language: lang, ignoreIllegals: true }).value : "",
})
  .use(texmath, { engine: katex, delimiters: "dollars", katexOptions: { throwOnError: false } })
  .use(markdownitFootnote)
  .use(markdownitTaskLists)
  .use((md) =>
    md.core.ruler.push("rank", (state) => {
      const open = state.tokens.filter((t) => t.type === "heading_open")
      const shift = Math.max(Math.min(...open.map((t) => Number(t.tag[1]))) - 2, 0)
      for (const t of open) t.attrSet("data-rank", Number(t.tag[1]) - shift)
    }),
  )
