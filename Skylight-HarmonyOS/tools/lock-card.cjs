// Run only in a build copy signed with Huawei's lock screen capability.
const fs = require('node:fs');
const path = require('node:path');
const file = path.join(__dirname, '../entry/src/main/resources/base/profile/form_config.json');
function configure(config, enabled) {
  config.forms = config.forms.filter(f => f.name !== 'AirLock');
  if (enabled) {
    const base = config.forms.find(f => f.name === 'AirSnapshot');
    if (!base) throw new Error('Missing AirSnapshot');
    config.forms.push({...base, name:'AirLock', src:'./ets/widget/AirLock.ets',
      displayName:'$string:lock_name', description:'$string:lock_desc',
      renderingMode:'singleColor', defaultDimension:'1*2', supportDimensions:['1*2'], isDefault:false});
  }
  return config;
}
if (require.main === module) {
  const option = process.argv[2];
  if (!['--enable','--disable'].includes(option)) throw new Error('Use --enable or --disable');
  const cfg = configure(JSON.parse(fs.readFileSync(file,'utf8')),option === '--enable');
  fs.writeFileSync(file,JSON.stringify(cfg,null,2)+'\n');
}
module.exports = {configure};
