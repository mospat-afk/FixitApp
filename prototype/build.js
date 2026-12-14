// Builds prototype/index.html from app.html with the server's engine (backend/core.js) inlined,
// so the prototype always runs the same rules as the server.   node prototype/build.js
'use strict';
const fs = require('fs');
const path = require('path');
const core = fs.readFileSync(path.join(__dirname, '../backend/core.js'), 'utf8');
if (/<\/script/i.test(core)) throw new Error('core.js must not contain </script>');
const html = fs.readFileSync(path.join(__dirname, 'app.html'), 'utf8').replace('/*__CORE__*/', () => '\n' + core);
fs.writeFileSync(path.join(__dirname, 'index.html'), html);
console.log('prototype/index.html built');
