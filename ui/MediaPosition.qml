import QtQuick
QtObject {
 id: clock
 property string key: ""
 property string lastKey: ""
 property bool playing: false
 property real rate: 1.0
 property real inferredRate: 0
 property real activeRate: 1.0
 property bool known: false
 property bool unsupportedSeen: false
 property bool localSeeked: false
 property bool hasAnchor: false
 property double baseUs: 0
 property double estBaseUs: 0
 property double sampledAt: 0
 property double estSampledAt: 0
 property double now: Date.now()
 property double lastSeekTs: 0
 property bool advancing: false
 property var savedByKey: ({})
 property var _velSamples: []
 readonly property real effectiveRate: activeRate
 readonly property double positionUs: known ? Math.max(0, baseUs + (advancing ? Math.max(0, now - sampledAt) * 1000 * activeRate : 0)) : 0
 readonly property double estimatedPositionUs: unsupportedSeen ? Math.max(0, estBaseUs + (advancing ? Math.max(0, now - estSampledAt) * 1000 * activeRate : 0)) : 0
 Component.onCompleted: activeRate = targetRate()
 function targetRate() {
  if (typeof inferredRate === "number" && Number.isFinite(inferredRate) && inferredRate > 0) return inferredRate;
  if (typeof rate === "number" && Number.isFinite(rate) && rate > 0) return rate;
  return 1.0;
 }
 function syncRate() {
  const nextRate = targetRate();
  if (Math.abs(nextRate - activeRate) < 0.001) return;
  freezeClocks();
  activeRate = nextRate;
  saveSnapshot(lastKey || key);
 }
 function _snapFallbackRate(r) {
  const stdRates = [0.25, 0.5, 0.75, 1.0, 1.25, 1.5, 1.75, 2.0, 2.5, 3.0];
  let best = r;
  let bestDiff = 1e9;
  for (let i = 0; i < stdRates.length; ++i) {
   const d = Math.abs(r - stdRates[i]);
   if (d < bestDiff) {
    bestDiff = d;
    best = stdRates[i];
   }
  }
  return bestDiff <= 0.12 ? best : Math.round(r * 100) / 100;
 }
 function _updateFallbackVelocity(sampleNow, sampleValueUs) {
  if (_velSamples.length > 0) {
   const prevSample = _velSamples[_velSamples.length - 1];
   const dtMs = sampleNow - prevSample.t;
   if (dtMs < 400) return;
   const stepRate = (sampleValueUs - prevSample.pos) / (dtMs * 1000.0);
   if (stepRate < -0.2 || stepRate > 3.8) {
    _velSamples = [{ t: sampleNow, pos: sampleValueUs }];
    return;
   }
  }
  const next = _velSamples.concat([{ t: sampleNow, pos: sampleValueUs }]);
  while (next.length > 2 && (sampleNow - next[0].t) > 4500) {
   next.shift();
  }
  _velSamples = next;
  if (next.length >= 2) {
   const first = next[0];
   const curr = next[next.length - 1];
   const spanS = (curr.t - first.t) / 1000.0;
   if (spanS >= 2.0) {
    const avgRate = ((curr.pos - first.pos) / 1000000.0) / spanS;
    if (avgRate >= 0.4 && avgRate <= 3.5) {
     const snapped = _snapFallbackRate(avgRate);
     if (Math.abs(snapped - targetRate()) >= 0.15) {
      inferredRate = snapped;
     }
    }
   }
  }
 }
 function saveSnapshot(targetKey) {
  if (!targetKey || targetKey === "|" || targetKey.indexOf("|") === 0) return;
  const copy = Object.assign({}, savedByKey);
  copy[targetKey] = {
   known: known,
   unsupportedSeen: unsupportedSeen,
   localSeeked: localSeeked,
   hasAnchor: hasAnchor,
   inferredRate: inferredRate,
   baseUs: known ? positionUs : 0,
   estBaseUs: unsupportedSeen ? estimatedPositionUs : estBaseUs
  };
  const keys = Object.keys(copy);
  while (keys.length > 24) {
   delete copy[keys.shift()];
  }
  savedByKey = copy;
 }
 function freezeClocks() {
  now = Date.now();
  const value = positionUs;
  const estValue = estimatedPositionUs;
  baseUs = value;
  sampledAt = now;
  estBaseUs = estValue;
  estSampledAt = now;
 }
 onRateChanged: syncRate()
 onInferredRateChanged: syncRate()
 onKeyChanged: {
  if (key === "" || key === "|" || key.indexOf("|") === 0) {
   // Transient empty title/metadata during browser pause must not wipe the current track's playhead.
   freezeClocks();
   saveSnapshot(lastKey);
   advancing = false;
   return;
  }
  if (key !== lastKey) {
   freezeClocks();
   saveSnapshot(lastKey);
   lastKey = key;
   lastSeekTs = 0;
   _velSamples = [];
   const prev = savedByKey[key];
   if (prev) {
    known = !!prev.known;
    unsupportedSeen = !!prev.unsupportedSeen;
    localSeeked = !!prev.localSeeked;
    hasAnchor = !!prev.hasAnchor;
    inferredRate = Number(prev.inferredRate || 0);
    baseUs = Number(prev.baseUs || 0);
    estBaseUs = Number(prev.estBaseUs || 0);
    sampledAt = now;
    estSampledAt = now;
   } else {
    known = false; unsupportedSeen = false; localSeeked = false; hasAnchor = false;
    inferredRate = 0;
    baseUs = 0; estBaseUs = 0; sampledAt = now; estSampledAt = now;
   }
   activeRate = targetRate();
  } else {
   now = Date.now();
   sampledAt = now;
   estSampledAt = now;
  }
  advancing = playing;
 }
 onPlayingChanged: {
  freezeClocks();
  advancing = playing;
  _velSamples = [];
  saveSnapshot(lastKey || key);
 }
 function seekTo(value) {
  if (typeof value !== "number" || !Number.isFinite(value) || value < 0) return false;
  now=Date.now(); baseUs=value; sampledAt=now; estBaseUs=value; estSampledAt=now; known=true; unsupportedSeen=false; localSeeked=true; hasAnchor=true; advancing=playing;
  _velSamples = [];
  saveSnapshot(key);
  return true;
 }
 function accept(sampleKey, value, reliable) {
  return acceptTimeline(
   sampleKey,
   value,
   reliable,
   arguments.length > 3 ? arguments[3] : undefined,
   arguments.length > 4 ? arguments[4] : undefined
  );
 }
 function acceptTimeline(sampleKey, value, reliable, sampleRate, sampleSeekTs) {
  if (sampleKey !== key || typeof value !== "number" || !Number.isFinite(value) || value < 0) return false;
  // Preserve any real known/seeked playhead when browsers (e.g. Firefox/Zen on pause) temporarily revert
  // to reporting Position=0 without timeline support, instead of rewinding the countdown to 0:00.
  if (reliable === false) {
   if (localSeeked) return false;
   now = Date.now();
   const carryUs = known ? positionUs : (unsupportedSeen ? estimatedPositionUs : estBaseUs);
   known = false; baseUs = 0;
   unsupportedSeen = true; estBaseUs = carryUs; estSampledAt = now; advancing = playing;
   _velSamples = [];
   saveSnapshot(sampleKey);
   return false;
  }
  if (localSeeked && value === 0) return false;
  now = Date.now();
  const hasRateArg = (typeof sampleRate === "number" && Number.isFinite(sampleRate) && sampleRate > 0);
  const hasSeekArg = (typeof sampleSeekTs === "number" && Number.isFinite(sampleSeekTs) && sampleSeekTs > 0);
  const hasExplicitSeek = hasSeekArg && sampleSeekTs > lastSeekTs;
  if (hasExplicitSeek) lastSeekTs = sampleSeekTs;
  const isLargeJump = known && Math.abs(value - positionUs) >= 2500000;
  if (hasRateArg) {
   inferredRate = sampleRate;
   _velSamples = [];
  } else if (hasExplicitSeek || isLargeJump) {
   _velSamples = [];
  } else if (playing) {
   _updateFallbackVelocity(now, value);
  }
  if (!hasExplicitSeek && !isLargeJump && known && advancing && !localSeeked && Math.abs(value - positionUs) < 1100000) {
   return true;
  }
  baseUs = value; sampledAt = now; known = true; unsupportedSeen = false; localSeeked = false; hasAnchor = true; advancing = playing;
  saveSnapshot(sampleKey);
  return true;
 }
 property var ticker: Timer { interval:250;repeat:true;running:(clock.known || clock.unsupportedSeen) && clock.playing;onTriggered:clock.now=Date.now() }
}
