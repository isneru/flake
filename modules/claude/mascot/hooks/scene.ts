export type Scene =
  | 'idle'
  | 'sleep'
  | 'waiting'
  | 'thinking'
  | 'writing'
  | 'read'
  | 'edit'
  | 'bash'
  | 'web'
  | 'agent'
  | 'ask'
  | 'other'
  | 'compacting'
  | 'hop'
  | 'sweat'

export type Role =
  | 'body'
  | 'shade'
  | 'eye'
  | 'crown'
  | 'cap'
  | 'trim'
  | 'paper'
  | 'ink'
  | 'tea'
  | 'steam'
  | 'dot'
  | 'lit'
  | 'glow'
  | 'unlit'
  | 'frame'
  | 'metal'
  | 'wood'
  | 'rim'
  | 'glass'
  | 'eraser'
  | 'pencil'
  | 'screen'
  | 'code'
  | 'codeTail'
  | 'ocean'
  | 'land'
  | 'bubble'
  | 'drop'
  | 'dust'

type Pixel = Role | null
type Canvas = { width: number; height: number; pixels: Pixel[] }
type Palette = Record<string, Role>

const MINI_WIDTH = 20
const MINI_HEIGHT = 8
const CLEAR = null

const MINI_BODY = ['.OOOOOO.', '.OOOOOO.', 'OOOOOOOO', '..O..O..']
const CROWN = ['Y.YY.Y', 'YYYYYY']
const NIGHTCAP = ['..CCCCCW', '.CCCCCC.']
const MINI_BUBBLE = [
  ['B'],
  ['BB', 'BB'],
  ['.B.', 'B.B', '.B.'],
  ['.BB.', 'BW.B', 'B..B', '.BB.'],
  ['.BBB.', 'BW..B', 'B...B', 'B...B', '.BBB.'],
  ['B...B', '.....', '.....', '.....', 'B...B'],
]
const SPARKLE = ['.Y.', 'YYY', '.Y.']
const MINI_CUP = ['MTM.', 'MMMM', 'MMM.']
const MINI_BULB = ['YYY', 'YYY', '.G.']
const MINI_LENS = ['GGG.', 'GlG.', 'GGG.', '...H']
const MINI_PENCIL = ['..P', '.U.', 'k..']
const MINI_QUESTION = ['YY.', '..Y', '.Y.', '...', '.Y.']
const MINI_MONITOR = ['FFFFFFF', 'FSSSSSF', 'FSSSSSF', 'FSSSSSF', 'FFFFFFF', '..FFF..']
const MINI_GLOBE = ['.XXX.', 'XXXXX', 'XXXXX', 'XXXXX', '.XXX.']
const LAND = [
  '..NN......N...',
  '.NNNN....NNN..',
  'NNNNN...NNNNN.',
  '.NNN.....NNNN.',
  '..NN......NN..',
  '...N.......N..',
  '..............',
]

function put(c: Canvas, x: number, y: number, color: Pixel): void {
  if (x >= 0 && x < c.width && y >= 0 && y < c.height) c.pixels[y * c.width + x] = color
}

function block(c: Canvas, x: number, y: number, w: number, h: number, color: Pixel): void {
  for (let dy = 0; dy < h; dy++) for (let dx = 0; dx < w; dx++) put(c, x + dx, y + dy, color)
}

function sprite(c: Canvas, rows: readonly string[], x: number, y: number, palette: Palette): void {
  rows.forEach((row, dy) => {
    for (let dx = 0; dx < row.length; dx++) {
      const color = palette[row[dx]!]
      if (color !== undefined) put(c, x + dx, y + dy, color)
    }
  })
}

type Pose = {
  y?: number
  eyes?: 'open' | 'closed' | 'left' | 'right'
  wave?: 'left' | 'right' | 'both'
  step?: boolean
  isCrowned?: boolean
}

function miniClawd(c: Canvas, pose: Pose = {}, x = 0): void {
  const y = pose.y ?? 4
  sprite(c, MINI_BODY, x, y, { O: 'body' })
  const shift = pose.eyes === 'left' ? -1 : pose.eyes === 'right' ? 1 : 0
  const eye = pose.eyes === 'closed' ? 'shade' : 'eye'
  put(c, x + 2 + shift, y + 1, eye)
  put(c, x + 5 + shift, y + 1, eye)
  if (pose.wave === 'left' || pose.wave === 'both') {
    put(c, x, y + 2, CLEAR)
    put(c, x, y + 1, 'body')
  }
  if (pose.wave === 'right' || pose.wave === 'both') {
    put(c, x + 7, y + 2, CLEAR)
    put(c, x + 7, y + 1, 'body')
  }
  if (pose.step) {
    put(c, x + 2, y + 3, CLEAR)
    put(c, x + 5, y + 3, CLEAR)
    put(c, x + 1, y + 3, 'body')
    put(c, x + 6, y + 3, 'body')
  }
  if (pose.isCrowned) sprite(c, CROWN, x + 1, y - 2, { Y: 'crown' })
}

function miniPaper(c: Canvas, lineLengths: readonly number[]): void {
  block(c, 10, 2, 5, 6, 'paper')
  lineLengths.forEach((length, i) => block(c, 11, 3 + i * 2, length, 1, 'ink'))
}

const clamp = (n: number, low: number, high: number) => Math.min(high, Math.max(low, n))
const every = (f: number, ticks: number) => Math.floor(f / ticks)

const MINI_SCENES: Record<Scene, (c: Canvas, f: number) => void> = {
  idle(c, f) {
    const look = (['open', 'open', 'left', 'open', 'right', 'open'] as const)[every(f, 30) % 6]
    miniClawd(c, { eyes: f % 40 === 0 ? 'closed' : look })
    sprite(c, MINI_CUP, 11, 5, { M: 'paper', T: 'tea' })
    const rise = every(f, 3) % 3
    put(c, 12 + (rise % 2), 4 - rise, 'steam')
  },
  sleep(c, f) {
    miniClawd(c, { eyes: 'closed' })
    const isExhale = every(f, 6) % 2 === 1
    if (isExhale) block(c, 1, 4, 6, 1, CLEAR)
    sprite(c, NIGHTCAP, 0, isExhale ? 3 : 2, { C: 'cap', W: 'trim' })
    const stage = every(f, 3) % 14
    const bubble = stage < 10 ? MINI_BUBBLE[Math.floor(stage / 2)] : stage === 10 ? MINI_BUBBLE[5] : undefined
    if (bubble) sprite(c, bubble, 9, 6 - bubble.length, { B: 'bubble', W: 'paper' })
  },
  waiting(c, f) {
    miniClawd(c, { eyes: 'right', step: every(f, 2) % 2 === 1 })
    const lit = every(f, 3) % 4
    for (let i = 0; i < 3; i++) put(c, 10 + i * 2, 6, i < lit ? 'dot' : 'unlit')
  },
  thinking(c, f) {
    const beat = every(f, 2) % 12
    miniClawd(c, { eyes: beat < 6 ? 'right' : 'open' })
    if (beat >= 1) put(c, 8, 3, 'dot')
    if (beat >= 2) put(c, 10, 2, 'dot')
    if (beat >= 3) {
      const isLit = beat >= 5 && beat <= 9
      const glass = isLit ? (f % 2 === 0 ? 'glow' : 'lit') : 'unlit'
      sprite(c, MINI_BULB, 13, 0, { Y: glass, G: 'frame' })
    }
  },
  writing(c, f) {
    const progress = f % 8
    miniClawd(c, { eyes: 'right', wave: f % 2 === 0 ? 'right' : undefined })
    miniPaper(c, [0, 1].map(i => clamp(progress - i * 4, 0, 3)))
  },
  read(c, f) {
    miniClawd(c, { eyes: 'right' })
    miniPaper(c, [3, 2])
    const sweep = every(f, 2) % 4
    sprite(c, MINI_LENS, 9 + (sweep < 2 ? sweep : 3 - sweep) * 2, every(f, 8) % 2 === 0 ? 2 : 4, {
      G: 'rim',
      l: 'glass',
      H: 'wood',
    })
  },
  edit(c, f) {
    const progress = f % 8
    const line = Math.floor(progress / 4)
    const length = progress % 4
    miniClawd(c, { eyes: 'right' })
    miniPaper(c, [0, 1].map(i => (i < line ? 3 : i === line ? length : 0)))
    sprite(c, MINI_PENCIL, 11 + length, 1 + line * 2, { P: 'eraser', U: 'pencil', k: 'ink' })
  },
  bash(c, f) {
    miniClawd(c, { eyes: 'right', wave: f % 2 === 0 ? 'right' : 'left' })
    sprite(c, MINI_MONITOR, 10, 2, { F: 'frame', S: 'screen' })
    for (let i = 0; i < 5; i += 2) {
      const head = (f + i * 2) % 5
      if (head < 3) put(c, 11 + i, 3 + head, 'code')
      if (head >= 1 && head <= 3) put(c, 11 + i, 2 + head, 'codeTail')
    }
  },
  web(c, f) {
    miniClawd(c, { eyes: 'right' })
    const spin = every(f, 2)
    MINI_GLOBE.forEach((row, y) => {
      for (let x = 0; x < row.length; x++) {
        if (row[x] === 'X') put(c, 11 + x, 2 + y, LAND[y + 1]![(x + spin) % 14] === 'N' ? 'land' : 'ocean')
      }
    })
    block(c, 12, 7, 3, 1, 'wood')
  },
  agent(c, f) {
    miniClawd(c, { eyes: 'right', wave: every(f, 2) % 2 === 0 ? 'right' : undefined, isCrowned: true })
    const x = 9 + (f % 14)
    miniClawd(c, { step: f % 2 === 1 }, x)
    if (f % 2 === 1) put(c, x - 1, 7, 'dust')
  },
  ask(c, f) {
    miniClawd(c, { eyes: 'right', wave: every(f, 3) % 2 === 0 ? 'right' : undefined })
    if (every(f, 4) % 4 !== 3) sprite(c, MINI_QUESTION, 11, 1, { Y: 'lit' })
  },
  other(c, f) {
    const phase = (['up', 'up', 'mid', 'down', 'down', 'mid'] as const)[f % 6]
    miniClawd(c, { eyes: 'right', wave: phase === 'down' ? 'right' : undefined })
    block(c, 9, 7, 6, 1, 'wood')
    put(c, 11, 6, 'metal')
    if (phase === 'up') {
      block(c, 15, 0, 3, 2, 'frame')
      block(c, 16, 2, 1, 3, 'wood')
    } else if (phase === 'mid') {
      block(c, 12, 0, 2, 2, 'frame')
      for (const [x, y] of [[14, 2], [15, 3], [16, 4]] as const) put(c, x, y, 'wood')
    } else {
      block(c, 11, 3, 2, 3, 'frame')
      block(c, 13, 4, 4, 1, 'wood')
      if (f % 6 === 3) for (const [x, y] of [[10, 5], [13, 6]] as const) put(c, x, y, 'lit')
    }
  },
  compacting(c, f) {
    const height = 3 - (every(f, 2) % 3)
    miniClawd(c, { eyes: 'right', wave: 'both' })
    block(c, 10, 2, 6, 1, 'frame')
    block(c, 10, 3, 1, 5, 'frame')
    block(c, 15, 3, 1, 5, 'frame')
    for (let i = 0; i < height; i++) block(c, 11, 7 - i, 4, 1, i % 2 === 0 ? 'paper' : 'ink')
    block(c, 11, 7 - height, 4, 1, 'metal')
    block(c, 12, 3, 2, 4 - height, 'metal')
  },
  hop(c, f) {
    const y = [4, 3, 2, 2, 3, 4][f % 6]!
    miniClawd(c, { y, wave: y < 4 ? 'both' : undefined })
    if (f % 2 === 0) {
      sprite(c, SPARKLE, 10, 1, { Y: 'lit' })
      sprite(c, SPARKLE, 15, 3, { Y: 'lit' })
    } else {
      sprite(c, SPARKLE, 12, 2, { Y: 'lit' })
    }
  },
  sweat(c, f) {
    miniClawd(c, { eyes: f % 20 === 0 ? 'closed' : 'open' })
    block(c, 8, 2 + (every(f, 3) % 3), 1, 2, 'drop')
  },
}

export function drawMiniScene(scene: Scene, frame: number): Canvas {
  const canvas = { width: MINI_WIDTH, height: MINI_HEIGHT, pixels: new Array<Pixel>(MINI_WIDTH * MINI_HEIGHT).fill(CLEAR) }
  MINI_SCENES[scene](canvas, frame)
  return canvas
}
