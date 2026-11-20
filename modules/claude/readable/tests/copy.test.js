import { expect, test } from 'claude-code/testing';
import { sourceOf } from '../hooks/register';
const TEXT = [
    'Intro with `code` and **bold**.',
    '',
    '## Os 3 commits novos',
    '',
    '| Ponto | O que fez | Estado |',
    '| --- | --- | --- |',
    '| 1. Testes | O `ReadModelIntegrationTest` passou | ✅ corrigido |',
    '| 2. Concorrência | Pôs a regra no `UPDATE` | ✅ passa |',
    '| 3. Fotos | Exportação local | ✅ |',
    '',
    '- first **item**',
    '- [x] second',
    '',
    'Outro.',
].join('\n');
test('a heading and two table rows copy as the raw heading and table', () => {
    const selected = [
        '## Os 3 commits novos',
        '',
        '┌───────┬───────────┬────────┐',
        '│ Ponto │ O que fez │ Estado │',
        '├───────┼───────────┼────────┤',
        '│ 1. Testes │ O ReadModelIntegrationTest passou │ ✅ corrigido │',
        '│ 2. Concorrência │ Pôs a regra no UPDATE │ ✅ passa │',
    ].join('\n');
    expect(sourceOf(TEXT, selected)).toBe([
        '## Os 3 commits novos',
        '',
        '| Ponto | O que fez | Estado |',
        '| --- | --- | --- |',
        '| 1. Testes | O `ReadModelIntegrationTest` passou | ✅ corrigido |',
        '| 2. Concorrência | Pôs a regra no `UPDATE` | ✅ passa |',
    ].join('\n'));
});
test('table rows alone keep the header', () => {
    expect(sourceOf(TEXT, '│ 3. Fotos │ Exportação local │ ✅ │')).toBe([
        '| Ponto | O que fez | Estado |',
        '| --- | --- | --- |',
        '| 3. Fotos | Exportação local | ✅ |',
    ].join('\n'));
});
test('a whole paragraph copies its markdown', () => {
    expect(sourceOf(TEXT, 'Intro with code and bold.')).toBe('Intro with `code` and **bold**.');
});
test('list items copy with their markers', () => {
    expect(sourceOf(TEXT, '• first item\n󰄲 second')).toBe('- first **item**\n- [x] second');
});
test('part of one block stays as drawn', () => {
    expect(sourceOf(TEXT, 'ReadModelIntegrationTest')).toBe(undefined);
    expect(sourceOf(TEXT, 'with code')).toBe(undefined);
});
test('text not in the message stays as drawn', () => {
    expect(sourceOf(TEXT, 'something else')).toBe(undefined);
});
