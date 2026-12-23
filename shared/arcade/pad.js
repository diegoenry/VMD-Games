// Reads the first game controller macOS knows and says what it does, a line each; see
// pad.tcl for the words. Started by the game, and ends when its input does.
ObjC.import('Foundation'); ObjC.import('GameController'); ObjC.import('CoreHaptics')
ObjC.bindFunction('poll', ['int', ['void *', 'unsigned int', 'int']])

function run() {
  const out = $.NSFileHandle.fileHandleWithStandardOutput, inp = $.NSFileHandle.fileHandleWithStandardInput
  const say = s => out.writeData($(s + '\n').dataUsingEncoding($.NSUTF8StringEncoding))
  // (the game's window is another program's: without this nothing is heard)
  try { $.GCController.setShouldMonitorBackgroundEvents(true) } catch (e) { }
  const loop = $.NSRunLoop.currentRunLoop
  const fds = $.NSMutableData.dataWithLength(8)
  const ask = $.NSData.alloc.initWithBase64EncodedStringOptions('AAAAAAEAAAA=', 0)   // file 0, anything to read
  const there = o => { try { return o && !o.isNil() } catch (e) { return false } }

  let pad = null, was = {}, x = 0, y = 0, engine = null, seen = 0, rest = ''
  const BUTTONS = [['X', 'buttonX'], ['Y', 'buttonY'], ['A', 'buttonA'], ['B', 'buttonB'], ['LB', 'leftShoulder'], ['RB', 'rightShoulder'],
    ['LT', 'leftTrigger'], ['RT', 'rightTrigger'], ['MENU', 'buttonMenu'], ['VIEW', 'buttonOptions']]

  function find() {
    const all = $.GCController.controllers
    for (let i = 0; i < all.count; i++) {
      const c = all.objectAtIndex(i)
      if (there(c.extendedGamepad)) return c
    }
    return null
  }
  function let_go() { for (const b in was) if (was[b]) say('up ' + b); was = {}; if (x || y) say('stick 0 0'); x = y = 0 }

  function look() {
    if (seen-- <= 0) {
      seen = 60
      const now = find()
      // (another one, or the same one back: a new object)
      if (pad && !$.GCController.controllers.containsObject(pad)) { let_go(); pad = null; engine = null; say('disconnected') }
      if (now && !pad) { pad = now; engine = null; say('connected ' + (ObjC.unwrap(pad.vendorName) || 'controller')) }
    }
    if (!pad) return
    const g = pad.extendedGamepad
    const nx = Math.round(g.leftThumbstick.xAxis.value * 50) / 50, ny = -Math.round(g.leftThumbstick.yAxis.value * 50) / 50
    if (nx != x || ny != y) { x = nx; y = ny; say('stick ' + x + ' ' + y) }
    const set = (n, on) => { if (!!was[n] != on) { was[n] = on; say((on ? 'down ' : 'up ') + n) } }
    for (const [n, k] of BUTTONS) { const b = g[k]; if (there(b)) set(n, was[n] ? b.value > 0.3 : b.value > 0.45) }
    const d = g.dpad
    set('LEFT', d.xAxis.value < -0.5); set('RIGHT', d.xAxis.value > 0.5); set('UP', d.yAxis.value > 0.5); set('DOWN', d.yAxis.value < -0.5)
  }

  function rumble(strength, seconds) {
    if (!pad || !there(pad.haptics)) return
    if (!engine) { engine = pad.haptics.createEngineWithLocality($('Default')); if (!there(engine)) { engine = null; return } engine.startAndReturnError(null) }
    const how = $.CHHapticEventParameter.alloc.initWithParameterIDValue($('HapticIntensity'), strength)
    const one = $.CHHapticEvent.alloc.initWithEventTypeParametersRelativeTimeDuration($('HapticContinuous'), $([how]), 0, seconds)
    const pattern = $.CHHapticPattern.alloc.initWithEventsParametersError($([one]), $([]), null)
    const player = engine.createPlayerWithPatternError(pattern, null)
    if (there(player)) player.startAtTimeError(0, null)
  }

  say('ready')
  for (;;) {
    loop.runUntilDate($.NSDate.dateWithTimeIntervalSinceNow(pad ? 0.004 : 0.02))
    try { look() } catch (e) { say('error ' + e); return }
    fds.setData(ask)
    if ($.poll(fds.mutableBytes, 1, 0) > 0) {
      const d = inp.availableData
      if (d.length == 0) return
      rest += ObjC.unwrap($.NSString.alloc.initWithDataEncoding(d, $.NSUTF8StringEncoding))
      const lines = rest.split('\n'); rest = lines.pop()
      for (const l of lines) {
        const w = l.split(' ')
        if (w[0] == 'quit') return
        // (a controller that cannot shake is still a controller)
        if (w[0] == 'rumble') { try { rumble(+w[1], +w[2]) } catch (e) { } }
      }
    }
  }
}
