// Type-check the same TS modules imported by ArkUI, then transpile them in memory for Node tests.
const fs = require('node:fs');
const path = require('node:path');
const root = path.resolve(__dirname, '..');
const ets = path.join(root, 'entry/src/main/ets');
let ts;
for (const moduleName of [
  process.env.SKYLIGHT_TYPESCRIPT,
  'typescript',
  '/Applications/Visual Studio Code.app/Contents/Resources/app/extensions/node_modules/typescript/lib/typescript.js'
]) {
  if (!moduleName) continue;
  try { ts = require(moduleName); break; } catch {}
}
if (!ts) throw new Error('Set SKYLIGHT_TYPESCRIPT to an existing typescript.js (TypeScript 5.5+).');
const options = { strict: true, skipLibCheck: true, noImplicitReturns: true, noEmit: true,
  module: ts.ModuleKind.Node16, target: ts.ScriptTarget.ES2020 };
const files = fs.readdirSync(path.join(ets, 'core')).filter(f => f.endsWith('.ts')).map(f => path.join(ets,'core',f));
const program = ts.createProgram(files, options);
const errors = ts.getPreEmitDiagnostics(program);
const format = { getCanonicalFileName: x => x, getCurrentDirectory: () => root, getNewLine: () => '\n' };
if (errors.length) throw new Error(ts.formatDiagnostics(errors, format));
function transpile(code, name) {
  const output = ts.transpileModule(code, { fileName: name + '.ts', reportDiagnostics: true,
    compilerOptions: { target: ts.ScriptTarget.ES2020, module: ts.ModuleKind.CommonJS, experimentalDecorators:true } });
  if (output.diagnostics.length) throw new Error(ts.formatDiagnostics(output.diagnostics, format));
  return output.outputText;
}
require.extensions['.ts'] = (mod, filename) => {
  if (!filename.startsWith(ets + path.sep)) throw new Error('Unexpected test module');
  mod._compile(transpile(fs.readFileSync(filename, 'utf8'), filename), filename);
};
module.exports = { ts, ets, root, transpile, core: name => require(path.join(ets, 'core', name + '.ts')) };
