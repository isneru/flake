import { expect, test } from 'claude-code/testing'

import { imagesIn } from '../hooks/register'

test('finds local paths and links in reading order, once each', async () => {
  const text = [
    'Saved to `/home/me/media/images/shot one.png` and ~/a/b.JPG.',
    'See ![chart](./out/chart.svg) or [the logo](assets/logo.webp "Logo").',
    'And again ~/a/b.JPG, in /tmp/claude/shot.png too.',
    'Opened file:///tmp/pic.gif then plain name icon.ico.',
  ].join('\n')
  expect(imagesIn(text)).toEqual([
    '/home/me/media/images/shot one.png',
    '~/a/b.JPG',
    './out/chart.svg',
    'assets/logo.webp',
    '/tmp/claude/shot.png',
    '/tmp/pic.gif',
    'icon.ico',
  ])
})

test('ignores non-images, partial matches and anything remote', async () => {
  expect(imagesIn('the png format, foo.pngx, /tmp/a.txt, example.com/page, x.png.bak')).toEqual([])
  expect(imagesIn('https://example.com/x/cat.png, [a](https://e.com/b.jpg), `ftp://h/c.gif`')).toEqual([])
})
