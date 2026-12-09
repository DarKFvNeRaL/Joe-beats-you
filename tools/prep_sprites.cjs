#!/usr/bin/env node
// Reproducible entry point for the source-animation normalization pipeline.
// The Python helper reuses the project's tested alpha-keying/pose cleanup,
// then writes fixed 307x539 canvases without clipping any sprite pixels.
const { spawnSync } = require('node:child_process');
const path = require('node:path');

const python = process.env.PYTHON || 'python3';
const helper = path.join(__dirname, 'prep_sprites.py');
const result = spawnSync(python, [helper, ...process.argv.slice(2)], { stdio: 'inherit' });
if (result.error) {
  console.error(`Could not launch ${python}: ${result.error.message}`);
  process.exit(1);
}
process.exit(result.status === null ? 1 : result.status);
