import { readFileSync } from 'node:fs'
import { pathToFileURL } from 'node:url'

const { unicodeMath } = await import(pathToFileURL(process.argv[2]).href)
const sources = JSON.parse(readFileSync(0, 'utf8'))
process.stdout.write(JSON.stringify(sources.map(src => unicodeMath(src.trim()))))
