// Extract immutable art data and render fixtures from the archived design.
// Run from project root. Only --assets updates runtime resources.
import { readFileSync, writeFileSync, mkdirSync } from 'node:fs'
import { createContext, runInContext } from 'node:vm'
const vm = createContext({})
for(const file of ['vendor/suncalc/suncalc','lunar','astronomy','sky','winter','scene']){
  let source = readFileSync('design/'+file+'.js','utf8')
  .replace('return {mask,colors}', 'return {mask,colors,palette}')
  .replace('return { width: CW','return { M, CLOUDS, BOAT, CLEAR_DAY, OVERCAST, WET, SNOWY, FOGGY, BAYER, buildLand, buildBank, width: CW')
  .replace('function moonCoords(d)', 'globalThis.tables = [[...moonLon],[...moonLat]]; function moonCoords(d)')
  runInContext(source,vm)
}
const {e,a,w,tables}=runInContext('({e:pixelWeather,a:astronomy,w:makeWinter(276,216,142),tables})',vm)
if(process.argv.includes('--assets')){
 const {mat,base,turn}=e.buildLand()
 const bytes=[mat,e.buildBank(),w.mask,base,turn].map(v=>Buffer.from(v.buffer))
 writeFileSync('PixelWeather/Terrain.bin',Buffer.concat(bytes))
 const colors=[...e.CLEAR_DAY.map(k=>k[1]),e.OVERCAST,e.WET,e.SNOWY,e.FOGGY]
 const design={stops:e.CLEAR_DAY.map(k=>k[0]),colors:colors.map(c=>[...c.rgb.flat(),...c.tone]),
 winter:w.palette,clouds:e.CLOUDS,boat:e.BOAT,dither:[...e.BAYER],tables}
 writeFileSync('PixelWeather/Artwork.json',JSON.stringify(design))
}
mkdirSync('build/reference',{recursive:true})
const scene=e.createScene()
// The archived prototype identifies events by their Russian display names.
const {strings} = JSON.parse(readFileSync('PixelWeather/Localizable.xcstrings', 'utf8'))
const eventNames = {
  Dawn: 'dawn', Sunrise: 'rise', 'Solar noon': 'noon', Sunset: 'set',
  'End of twilight': 'dusk', Moonrise: 'moonrise', Moonset: 'moonset'
}
const eventKeys = Object.fromEntries(Object.entries(eventNames).map(([name, key]) =>
  [strings[name].localizations.ru.stringUnit.value, key]
))
const cases=[]
for(const [name,day,index,kind,frozen] of [
 ['day','2026-06-21',0,'clear',false],['night','2026-06-21',12,'clear',false],
 ['snow','2026-12-24',1,'snow',true],['ice','2026-12-24',0,'clear',true],
 ['sunset','2026-09-10',7,'clear',false],['rain','2026-06-21',2,'rain',false],
 ['fog','2026-04-10',0,'fog',false],['storm','2026-05-04',3,'storm',false],
 ['cloud','2026-03-29',2,'cloud',false],['moon','2026-12-24',12,'clear',true]
]){
 a.setDate(day)
 const mix=Object.fromEntries(['clear','cloud','fog','rain','storm','snow'].map(k=>[k,Number(k===kind)]))
 mix.drops=mix.rain*.58+mix.storm
 mix.flakes=mix.snow*.46
 const moment=a.at(index)
 const colors=scene.render({moment,phase:a.phase,mix,t:0,drift:0,wind:.5,frozen})
 writeFileSync('build/reference/'+name+'.rgb',Buffer.from(Array.from(scene.idx,i=>colors[i]).flat()))
 cases.push({name,kind,frozen,moment,phase:a.phase,start:a.instant(0)/1000,index,events:a.events.map(e=>({label:eventKeys[e.label],time:a.instant(e.index)/1000}))})
}
writeFileSync('build/reference/cases.json',JSON.stringify(cases))


const year=[]
for(let i=0;i<365;i++){
 a.setDate(new Date(Date.UTC(2026,0,i+1)).toISOString().slice(0,10))
 // The demo uses midnight for its phase. Match the live forecast at the start instead.
 const start=a.instant(0)
 const phase=runInContext('lunar',vm).phaseAt(start)
 year.push({start:start/1000,phase,events:a.events.map(e=>({label:eventKeys[e.label],time:a.instant(e.index)/1000}))})
}
writeFileSync('build/reference/year.json',JSON.stringify(year))
