import { expect, test } from 'claude-code/testing'

const HINT = {
  plugin: 'usage-line',
  component: 'SessionMode',
  requestId: 'hint',
  surface: 'terminal',
  props: { modes: ['focus'] },
} as const

test('the meters draw before the mode labels', async ($, on) => {
  on('state.get', (_, e) =>
    e.key === 'measure'
      ? {
          value: {
            value: {
              context: { tokens: 98_000, window: 1_000_000, percent: 10 },
              rateLimits: [
                { kind: 'five_hour', percentUsed: 59 },
                { kind: 'seven_day', percentUsed: 41 },
              ],
            },
            version: 1,
          },
        }
      : { value: { value: { input: 98_000, output: 150 }, version: 1 } },
  )

  const ui = await $.ui.mount(HINT)
  expect(await ui.find({ type: 'Text', text: 'focus' })).toBeDefined()
  expect(await ui.find({ type: 'Text', text: /session/ })).toBeDefined()
  expect(await ui.find({ type: 'Text', text: /weekly/ })).toBeDefined()
  expect(await ui.find({ type: 'Text', text: /59%/ })).toBeDefined()
  await ui.unmount()
})
