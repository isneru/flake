import { expect, test } from 'claude-code/testing'

const TEXT = [
  '# Title',
  'Some **bold**, *italic*, `code`, $x^2$ and a [link](https://example.com).',
  '## Steps',
  '1. first',
  '2. second',
  '   - nested',
  '> quoted',
  '| a | b |',
  '|---|--:|',
  '| 1 | 2 |',
  '```ts',
  'const x = 1',
  '```',
  '---',
].join('\n')

const draw = ($: any) =>
  $.ui.mount({
    plugin: 'readable',
    surface: 'terminal',
    component: 'AssistantMessage',
    viewport: { columns: 100, rows: 40 },
    props: { text: TEXT, isFirstOfReply: true },
  })

const texts = (node: any): string[] =>
  typeof node === 'string' ? [node]
    : !node || typeof node !== 'object' ? []
      : [
        ...(typeof node.props?.source === 'string' ? [node.props.source] : []),
        ...(Array.isArray(node.children) ? node.children : [node.children]).flatMap(texts),
      ]

test('draws a reply glow-style on the terminal', async $ => {
  const ui = await draw($)
  const tree = await ui.drawn()
  const all = texts(tree).join('')
  expect(tree).toMatchObject({ type: 'Box' })
  expect(all).toContain('# Title')
  expect(all).toContain('## Steps')
  expect(all).toContain('*')
  expect(all).toContain('┌')
  expect(all).toContain('const x = 1')
  expect(all).not.toContain('ts ─')
  expect(all).toContain('┘const x = 1')
  expect(all).not.toContain('│ const')
  expect(all).not.toContain('╭')
})

test('a table right after a paragraph line still draws as a table', async $ => {
  const ui = await $.ui.mount({
    plugin: 'readable',
    surface: 'terminal',
    component: 'AssistantMessage',
    viewport: { columns: 100, rows: 40 },
    props: { text: '**Keys**\n| Key | Does |\n| --- | --- |\n| `+` | Zoom in |', isFirstOfReply: true },
  })
  const all = texts(await ui.drawn()).join('')
  expect(all).toContain('┌')
  expect(all).toContain('Zoom in')
  expect(all).not.toContain('| Key |')
})

test('a task list draws a checkbox in place of the bullet', async $ => {
  const ui = await $.ui.mount({
    plugin: 'readable',
    surface: 'terminal',
    component: 'AssistantMessage',
    viewport: { columns: 100, rows: 40 },
    props: { text: '- [x] done\n- [ ] todo\n- plain', isFirstOfReply: true },
  })
  const all = texts(await ui.drawn()).join('')
  expect(all).toContain('\u{f0132}done')
  expect(all).toContain('\u{f0131}todo')
  expect(all).toContain('-plain')
  expect(all).not.toContain('[ ]')
})

test('an ordered task list keeps its numbers beside the checkbox', async $ => {
  const ui = await $.ui.mount({
    plugin: 'readable',
    surface: 'terminal',
    component: 'AssistantMessage',
    viewport: { columns: 100, rows: 40 },
    props: { text: '1. [x] done\n2. [ ] todo\n3. plain', isFirstOfReply: true },
  })
  const all = texts(await ui.drawn()).join('')
  expect(all).toContain('1. \u{f0132}done')
  expect(all).toContain('2. \u{f0131}todo')
  expect(all).toContain('3. plain')
  expect(all).not.toContain('[ ]')
})

test('a table wider than the screen wraps its cells instead of falling back', async $ => {
  const long = 'Os testes partilham a mesma base em memória e um deles apaga a rota com commit, por isso o outro falha.'
  const ui = await $.ui.mount({
    plugin: 'readable',
    surface: 'terminal',
    component: 'AssistantMessage',
    viewport: { columns: 60, rows: 40 },
    props: { text: `| # | Problema | Gravidade |\n|---|---|---|\n| 1 | ${long} | Alta |\n| 2 | Curto | Baixa |`, isFirstOfReply: true },
  })
  const all = texts(await ui.drawn()).join('')
  expect(all).toContain('┌')
  expect(all).toContain('Gravidade')
  expect(all).toContain('commit,')
  expect(all).not.toContain('| # |')
  expect(all).not.toContain('Problema:')
})

test('a paragraph wraps at 90 columns on a wide terminal while a code block keeps the width', async $ => {
  const ui = await $.ui.mount({
    plugin: 'readable',
    surface: 'terminal',
    component: 'AssistantMessage',
    viewport: { columns: 200, rows: 40 },
    props: { text: 'word '.repeat(60) + '\n\n```\nx\n```', isFirstOfReply: true },
  })
  const widths: number[] = []
  const walk = (node: any) => {
    if (!node || typeof node !== 'object') return
    if (typeof node.props?.width === 'number') widths.push(node.props.width)
    ;(Array.isArray(node.children) ? node.children : [node.children]).forEach(walk)
  }
  walk(await ui.drawn())
  expect(widths).toContain(90)
  expect(widths).toContain(196)
})
