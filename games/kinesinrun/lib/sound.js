// Plays Kinesin Run's sounds: osascript -l JavaScript sound.js <folder of sounds>
//
// One program for the whole game, told what to do a line at a time on its standard input:
//   play name volume | music n (layers heard, 0-4) | dip | level v | where name | quit
// It says "ready", or "error words". It ends when it is told to, or when the program that
// started it is gone (the end of its input).
ObjC.import('AVFoundation'); ObjC.import('Foundation')

function run(argv) {
  const dir = argv[0], players = {}, loops = []
  const input = $.NSFileHandle.fileHandleWithStandardInput
  const output = $.NSFileHandle.fileHandleWithStandardOutput
  const say = s => output.writeData($(s + '\n').dataUsingEncoding($.NSUTF8StringEncoding))
  const load = f => $.AVAudioPlayer.alloc.initWithContentsOfURLError($.NSURL.fileURLWithPath(dir + '/' + f), null)
  let level = 0, layers = 0

  const files = ObjC.deepUnwrap($.NSFileManager.defaultManager.contentsOfDirectoryAtPathError(dir, null)) || []
  for (const f of files.filter(f => f.endsWith('.wav')).sort()) {
    const name = f.slice(0, -4)
    // two of each short sound, so that one may still ring while the next begins
    const copies = name.startsWith('music') ? [load(f)] : [load(f), load(f)]
    if (copies.some(p => !p || p.isNil())) { say('error cannot play ' + f); return }
    for (const p of copies) { p.volume = 0; p.prepareToPlay }
    if (name.startsWith('music')) { copies[0].numberOfLoops = -1; loops.push(copies[0]) } else players[name] = { copies, turn: 0 }
  }
  if (!loops.length) { say('error no sounds in ' + dir); return }
  const mix = (fade, part) => loops.forEach((p, i) => p.setVolumeFadeDuration(i < layers ? level * part : 0, fade))
  // all layers run from the same moment, heard or not, so that they stay together
  const start = loops[0].deviceCurrentTime + 0.15
  for (const p of loops) p.playAtTime(start)
  say('ready')

  let text = ''
  while (true) {
    const data = input.availableData
    if (data.length == 0) return
    text += ObjC.unwrap($.NSString.alloc.initWithDataEncoding(data, $.NSUTF8StringEncoding))
    let end
    while ((end = text.indexOf('\n')) >= 0) {
      const [word, a, b] = text.slice(0, end).split(' ')
      text = text.slice(end + 1)
      if (word == 'quit') return
      if (word == 'level') { level = parseFloat(a) || 0; mix(0.1, 0.62) }
      if (word == 'music') { layers = parseInt(a) || 0; mix(0.6, 0.62) }
      if (word == 'dip') { mix(0.02, 0.12); $.NSThread.sleepForTimeInterval(0.02); mix(1.1, 0.62) }
      const s = players[a]
      if (word == 'play' && s) {
        // (a sound that has ended plays again only when it is stopped and made ready first)
        const p = s.copies[s.turn = 1 - s.turn]
        p.stop; p.currentTime = 0; p.volume = level * (parseFloat(b) || 0); p.prepareToPlay; p.play
      }
      if (word == 'where' && s) { const p = s.copies[s.turn]; say('at ' + p.currentTime.toFixed(3) + ' ' + p.playing) }
    }
  }
}
