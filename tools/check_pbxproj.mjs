import { createRequire } from 'module';

const require = createRequire(import.meta.url);
const xcode = require('D:/dsh-toolchain/cache/node-pbx/node_modules/xcode');

const proj = xcode.project('D:/dshworkspace/moba/dsh-ios-browser/DSHLanBrowser.xcodeproj/project.pbxproj');
try {
  proj.parseSync();
  console.log('PARSE OK');
} catch (e) {
  console.log('PARSE ERROR:', e.message);
  process.exit(1);
}

const targets = proj.pbxNativeTargetSection();
console.log('targets:', Object.keys(targets).filter(k => !k.endsWith('_comment')));
const native = targets['13A7A0FB1A2B3C4D5E6F7081'] || null;
const configs = proj.pbxXCBuildConfigurationSection();
for (const key of Object.keys(configs)) {
  if (key.endsWith('_comment')) continue;
  const c = configs[key];
  const name = c.name || '';
  const b = c.buildSettings || {};
  if (b.PRODUCT_BUNDLE_IDENTIFIER) {
    console.log('config', name, 'bundle', b.PRODUCT_BUNDLE_IDENTIFIER, 'sdk', b.IPHONEOS_DEPLOYMENT_TARGET);
  }
}
const files = proj.pbxFileReferenceSection();
const swift = Object.values(files).filter(v => v && typeof v === 'object' && String(v.path || '').endsWith('.swift'));
console.log('swift file refs:', swift.map(v => v.path));
