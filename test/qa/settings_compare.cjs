// Offline comparison of the board DOM rectangles with the corresponding
// Flutter render boxes. Run by settings_visual_test.dart after rendering.
const fs = require('node:fs');
const path = require('node:path');
if (process.env.KUBUS_RUN_VISUAL_QA !== '1') process.exit(0);
const dir = process.argv[2];
const read = file => JSON.parse(fs.readFileSync(path.join(dir, file), 'utf8'));
const boards = read('boards.json');
const rows = [['board','role','drawing','Flutter','drawing x y w h','Flutter x y w h','delta x y w h','reason']];
const stats = [['board','reference','matched','within 1','over 1','drawing only','Flutter only']];
const fmt = box => box?.map(n => +n.toFixed(2)).join(' ') ?? '';
const norm = text => text.replace(/\s+/g,' ').trim();
const reasons = {
  title: 'The CSS transform includes font ascent. The square title reserves the full painted ramp.',
  identity: 'The identity uses a flexible column for longer account names.',
  body: 'Flutter reserves the full scroll extent and tail below the content.',
  text: 'Flutter paragraph line height and available width versus CSS inline or block bounds.',
  icon: 'Family glyph box inside its control. SVG bounds and Flutter layout can differ.',
  button: 'Intrinsic text measurement and square button padding.',
  invite: 'Text wraps at the available invitation width.',
  dialog: 'Intrinsic text wrapping, padding and the bottom or centre anchor.',
  actions: 'End-aligned wrap inside the dialog.',
  verify: 'The status uses a flexible text child following the mark.',
  numbers: 'Wrap of three equal cells with shared grid gutters.',
  category: 'The measured title ramp and identity set the start of the category list.',
  categories: 'Bounds of the laid-out category targets.',
  steps: 'Union of the heading and square-choice rows in this group.',
  middle: 'The heading is inset to match the first row icon.',
  detail: 'Height follows the selected control group and any wrapped text.',
  row: 'The row follows the natural height of the title or preceding content.',
  step: 'Natural label and help line metrics determine the row height.',
  square: 'Vertically centred in the actual choice row.'
};
const roles = new Set(Object.keys(reasons).concat(['avatar','back','search','cell','rail','overlay','heading','marker']));
function union(role, parts) {
  const x = Math.min(...parts.map(p => p.box[0]));
  const y = Math.min(...parts.map(p => p.box[1]));
  return {role, text:role, box:[x,y,
    Math.max(...parts.map(p=>p.box[0]+p.box[2]))-x,
    Math.max(...parts.map(p=>p.box[1]+p.box[3]))-y]};
}
for (const [name, board] of Object.entries(boards)) {
  const raw = read(name+'.json');
  const actual = [];
  for (const w of raw) {
    const role = w.role === 'page_back' ? 'back'
      : w.role === 'settings_confirmation' ? 'dialog' : w.role.replace(/^settings_/,'');
    if (roles.has(role)) actual.push({...w,role});
  }
  const by = r => actual.filter(w=>w.role === r);
  // A single Flutter paragraph can correspond to several HTML spans.
  // Keep the full Flutter box for each fragment and flag this explicitly.
  for(const w of by('text')){
    const parts=board.filter(ref=>ref.role==='text' && ref.text.length>20 && norm(w.text)!==norm(ref.text) && norm(w.text).includes(norm(ref.text)));
    if(parts.length>1){
      actual.splice(actual.indexOf(w),1,...parts.map(ref=>({...w,text:ref.text,combined:true})));
    }
  }
  if (by('dialog').length) actual.push({...raw.find(w=>w.role==='settings_frame'),role:'overlay'});
  if (by('category').length) {
    actual.push(union('categories',by('category')));
    const first = by('row')[0];
    const label = by('text').find(w=>Math.abs(w.box[0]-first.box[0]-13)<1 && w.box[1]<first.box[1]);
    if (label) actual.push(union('middle',[label,...by('row')]));
  }
  if (name.includes('privacy')) {
    const checks=by('step');
    for (const part of [checks.slice(0,-1),checks.slice(-1)]) {
      const first=part[0];
      const label=by('text').find(w=>Math.abs(w.box[0]-first.box[0])<1 && Math.abs(w.box[1]+w.box[3]+8-first.box[1])<1);
      if (label) actual.push(union('steps',[label,...part]));
    }
  }
  let exact=0, diff=0, absent=0;
  function record(ref,w,delta,reason) {
    rows.push([name,ref?.role??w.role,norm(ref?.text??''),norm(w?.text??''),fmt(ref?.box),fmt(w?.box),fmt(delta),reason]);
  }
  for (const ref of board) {
    const options = by(ref.role).filter(w=>ref.role!=='text' ||
      norm(w.text)===norm(ref.text) || (norm(ref.text).length>20 && norm(w.text).includes(norm(ref.text))));
    const distance = w=>Math.hypot(w.box[0]-ref.box[0],w.box[1]-ref.box[1]);
    const w=options.sort((a,b)=>distance(a)-distance(b))[0];
    if (!w) {
      absent++;
      record(ref,null,null,ref.role==='text' ? 'No separate paragraph. Check combined copy or split inline spans in the pair.' : 'No corresponding Flutter box. Check the pair.');
      continue;
    }
    actual.splice(actual.indexOf(w),1);
    const delta=w.box.map((v,i)=>v-ref.box[i]);
    if (delta.some(v=>Math.abs(v)>1)) {
      diff++;
      const reason=w.combined ? 'This HTML span shares a Flutter paragraph with the adjacent sentence.'
        : ref.role==='text' && Math.abs(delta[0]-13)<.1 ? 'The middle heading has a 13 px left inset. Its visible text aligns with the row icon.'
        : ref.role==='text' && delta[2]>10 ? 'Flutter lays the paragraph out in flexible space. The CSS span ends at the last character.'
        : reasons[ref.role]??'Placement follows the measured parent. Inspect the pair.';
      record(ref,w,delta,reason);
    } else exact++;
  }
  for (const w of actual) record(null,w,null,w.role==='text' ?
    'Flutter exposes a separate label inside a composed HTML element.' : 'Additional Flutter box. Inspect the pair.');
  stats.push([name,board.length,exact+diff,exact,diff,absent,actual.length]);
}
for(const [file,data] of [['rectangles.tsv',rows],['comparison.tsv',stats]])
  fs.writeFileSync(path.join(dir,file),data.map(r=>r.join('\t')).join('\n')+'\n');
console.log(stats.length-1,'boards',rows.length-1,'exceptions');

// A local review index. Each link opens the original 1:1 pair.
const list = stats.slice(1).map(([name,total,,within,over]) =>
  '<figure><figcaption><a href="'+name+'-pair.png">'+name+'</a> · '+within+' of '+total+
  ' within 1 px · '+over+' differences · <a href="'+name+'.json">measurements</a></figcaption>'+
  '<a href="'+name+'-pair.png"><img alt="Drawing and Flutter frame for '+name+
  '" loading="lazy" src="'+name+'-pair.png"></a></figure>').join('\n');
fs.writeFileSync(path.join(dir,'index.html'), '<!doctype html><html lang="en"><meta charset="utf-8">'+
  '<meta name="viewport" content="width=device-width,initial-scale=1"><title>Settings comparison</title>'+
  '<style>body{margin:4vw auto;max-width:1450px;padding:0 21px;background:#f4f5f2;color:#11181b;font:17px/1.5 system-ui}'+
  'figure{margin:48px 0}figcaption{margin-bottom:13px}a{color:#1454c3}img{display:block;max-width:100%;height:auto}</style>'+
  '<h1>Settings</h1><p>The approved drawing is on the left. The Flutter frame is on the right. Open a pair for the full size.</p>'+
  '<p><a href="comparison.tsv">Board totals</a> · <a href="rectangles.tsv">Rectangle differences and reasons</a></p>'+list+'</html>');
