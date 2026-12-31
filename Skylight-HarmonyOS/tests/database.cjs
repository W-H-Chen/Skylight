const { DatabaseSync } = require('node:sqlite');
const { core } = require('./load.cjs');
const { Archive } = core('history');
const { Profile, Sample } = core('air');
class MemoryDatabase {
  db = new DatabaseSync(':memory:');
  async batch(ops) {
    this.db.exec('BEGIN IMMEDIATE');
    try {
      for (const {sql,params} of ops) this.db.prepare(sql).run(...params);
      this.db.exec('COMMIT');
    } catch(e) { this.db.exec('ROLLBACK'); throw e; }
  }
  async query({sql,params}) {
    const s = this.db.prepare(sql);
    s.setReturnArrays(true);
    return s.all(...params);
  }
}
async function memory() {
  const db = new MemoryDatabase();
  const archive = new Archive(db);
  await archive.open();
  return { db, archive };
}
const profile = (key='first', id='111111111111') => Object.assign(new Profile(), {key,name:key,device:id,endpoint:'http://10.9.0.7'});
const sample = (time,v=600,id='111111111111') => Object.assign(new Sample(), {at:time,device:id,values:[0,11,v,21.5,null,null]});
module.exports = {memory,profile,sample,MemoryDatabase};
