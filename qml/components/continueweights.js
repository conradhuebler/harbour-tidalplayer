// Claude Generated
// Shares of the sources of "Keep playing" (Settings): whole percent values that
// always add up to 100. Stored as one string, "radio:40,similar:30,...".
.pragma library

var KEYS = ["radio", "similar", "albums", "stations", "playlists", "suggestions"]
var DEFAULT = "radio:50,similar:50"

function zero() {
    var w = {}
    for (var i = 0; i < KEYS.length; ++i) w[KEYS[i]] = 0
    return w
}

// Scales values with the given sum up or down to exactly `total`, in whole
// numbers (largest remainder). Without any weight the shares are equal.
function fit(values, keys, total) {
    var out = {}, sum = 0, i
    for (i = 0; i < keys.length; ++i) sum += Math.max(0, values[keys[i]] || 0)
    var parts = [], used = 0
    for (i = 0; i < keys.length; ++i) {
        var exact = sum > 0 ? Math.max(0, values[keys[i]] || 0) * total / sum : total / keys.length
        out[keys[i]] = Math.floor(exact)
        used += out[keys[i]]
        parts.push({ key: keys[i], frac: exact - Math.floor(exact) })
    }
    parts.sort(function(a, b) {
        return b.frac !== a.frac ? b.frac - a.frac : keys.indexOf(a.key) - keys.indexOf(b.key)
    })
    for (i = 0; used < total && i < parts.length; ++i, ++used) out[parts[i].key] += 1
    return out
}

function parse(text) {
    var w = zero(), parts = String(text || "").split(","), i, any = false
    for (i = 0; i < parts.length; ++i) {
        var kv = parts[i].split(":")
        if (kv.length !== 2 || KEYS.indexOf(kv[0]) < 0) continue
        var n = parseInt(kv[1], 10)
        if (isNaN(n) || n <= 0) continue
        w[kv[0]] = n
        any = true
    }
    if (!any) return parse(DEFAULT)
    return fit(w, KEYS, 100)
}

function serialize(w) {
    var out = []
    for (var i = 0; i < KEYS.length; ++i) out.push(KEYS[i] + ":" + (w[KEYS[i]] || 0))
    return out.join(",")
}

// One share was set by hand: the others share what is left, in proportion to
// what they had (equally when they had nothing).
function setShare(w, key, value) {
    var v = Math.max(0, Math.min(100, Math.round(value)))
    var others = [], i
    for (i = 0; i < KEYS.length; ++i) if (KEYS[i] !== key) others.push(KEYS[i])
    var out = fit(w, others, 100 - v)
    out[key] = v
    return out
}

function evenly() {
    return fit(zero(), KEYS, 100)
}

// Keys with a share, biggest first - for texts and for the request.
function active(w) {
    var keys = []
    for (var i = 0; i < KEYS.length; ++i) if ((w[KEYS[i]] || 0) > 0) keys.push(KEYS[i])
    keys.sort(function(a, b) { return w[b] - w[a] })
    return keys
}
