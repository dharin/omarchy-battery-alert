function batteryHealthPercent(status) {
  var lines = String(status || "").split(/\r?\n/)
  for (var i = 0; i < lines.length; i++) {
    if (lines[i].indexOf("health\t") !== 0) continue
    var value = Number(lines[i].slice(7).replace(/%$/, ""))
    return isFinite(value) && value >= 1 && value <= 100 ? Math.round(value) : -1
  }
  return -1
}

function healthAdviceKey(percent) {
  if (!isFinite(percent) || percent < 1 || percent > 100) return "unavailable"
  return percent < 80 ? "degraded" : "good"
}

function shouldShow(batteryCritical, previewMode, dismissed) {
  return previewMode || (batteryCritical && !dismissed)
}

function shouldLatchDismissal(previewMode, batteryCritical) {
  return !previewMode || batteryCritical
}

if (typeof module !== "undefined") {
  module.exports = {
    batteryHealthPercent: batteryHealthPercent,
    healthAdviceKey: healthAdviceKey,
    shouldShow: shouldShow,
    shouldLatchDismissal: shouldLatchDismissal
  }
}
