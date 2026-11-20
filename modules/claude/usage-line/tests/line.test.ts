import { expect, test } from 'claude-code/testing'

import { count, filled, tone } from '../hooks/register'

test('the bar fills in whole cells and clamps', async () => {
  expect(filled(0)).toBe(0)
  expect(filled(50)).toBe(6)
  expect(filled(130)).toBe(12)
})

test('the colour turns at half and at four fifths', async () => {
  expect(tone(49)).toBe('success')
  expect(tone(50)).toBe('warning')
  expect(tone(80)).toBe('error')
})

test('counts shorten to k and M', async () => {
  expect(count(150)).toBe('150')
  expect(count(98_400)).toBe('98k')
  expect(count(1_234_567)).toBe('1.2M')
})
