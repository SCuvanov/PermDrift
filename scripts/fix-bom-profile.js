const fs = require('fs');
const path = require('path');

function walk(dir, fn) {
    for (const ent of fs.readdirSync(dir, { withFileTypes: true })) {
        const p = path.join(dir, ent.name);
        if (ent.isDirectory()) {
            walk(p, fn);
        } else if (typeof fn === 'function') {
            fn(p);
        }
    }
}

walk('force-app', (p) => {
    if (!p.endsWith('.cls')) return;
    let buf = fs.readFileSync(p);
    if (buf.length >= 3 && buf[0] === 0xef && buf[1] === 0xbb && buf[2] === 0xbf) {
        buf = buf.subarray(3);
    }
    fs.writeFileSync(p, buf);
});

console.log('Done: stripped UTF-8 BOM from Apex .cls under force-app/');
