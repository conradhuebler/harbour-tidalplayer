// Claude Generated
//
// Python-free TIDAL client: talks to the TIDAL REST API directly.
//
// Plain ES5 on purpose (no let/const/arrow functions/Promise) so the same file
// runs in Qt 5.6 (Sailfish OS) and in Qt 6 (desktop). Network access goes
// through one injectable `http` function, XMLHttpRequest by default.
//
// Every public method of `Client` takes a node-style callback `cb(err, result)`.
// `err` is `{status, message, body}` or null.
//
// Provenance: the endpoints, parameters, the device-authorization login and the
// OAuth client credentials follow the community library python-tidal
// (https://github.com/tamland/python-tidal, LGPL-3.0), the upstream of the
// `tidalapi` module this client replaces. They were checked against the live
// API on 2026-12-20 (see test/rest_live_test.qml). TIDAL publishes no
// documentation for api.tidal.com/v1 and /v2; any of it may change.
.pragma library

var API_V1 = "https://api.tidal.com/v1/";
var API_V2 = "https://api.tidal.com/v2/";
var AUTH = "https://auth.tidal.com/v1/oauth2/";
var IMAGES = "https://resources.tidal.com/images/";
var CLIENT_VERSION = "2025.7.16";
var SCOPE = "r_usr w_usr w_sub";

// ---------------------------------------------------------------- helpers

var B64 = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/";
function b64decode(s) {
    var out = "", bits = 0, acc = 0, i, c;
    for (i = 0; i < s.length; i++) {
        c = B64.indexOf(s.charAt(i));
        if (c < 0) continue;                 // padding
        acc = (acc << 6) | c;
        bits += 6;
        if (bits >= 8) {
            bits -= 8;
            out += String.fromCharCode((acc >> bits) & 0xff);
        }
    }
    return out;
}
// python-tidal config.py stores the public client credentials double-encoded.
var CLIENT_ID = b64decode(b64decode("WmxneVNuaGtiVzUw") + b64decode("V2xkTE1HbDRWQT09"));
var CLIENT_SECRET = b64decode(b64decode("TVU1dU9VRm1SRUZxZUhKblNrWktZa3RPVjB4bFFY")
                              + b64decode("bExSMVpIYlVsT2RWaFFVRXhJVmxoQmRuaEJaejA9"));

function enc(v) { return encodeURIComponent(String(v)); }

function formEncode(params) {
    var parts = [], k;
    for (k in params) {
        if (params.hasOwnProperty(k) && params[k] !== undefined && params[k] !== null)
            parts.push(enc(k) + "=" + enc(params[k]));
    }
    return parts.join("&");
}

function xhrHttp(method, url, headers, body, cb) {
    var x = new XMLHttpRequest();
    x.open(method, url);
    var k;
    for (k in headers) if (headers.hasOwnProperty(k)) x.setRequestHeader(k, headers[k]);
    x.onreadystatechange = function() {
        if (x.readyState !== 4) return;
        var json = null;
        try { json = JSON.parse(x.responseText); } catch (e) { json = null; }
        cb(x.status, json, x.responseText, { etag: x.getResponseHeader("etag") });
    };
    x.send(body === undefined || body === null ? null : body);
}

function nowSec() { return Math.floor(Date.now() / 1000); }

// Image of a catalogue item: TIDAL stores a UUID, the CDN wants it with slashes.
function imageUrl(uuid, dim) {
    if (!uuid) return "";
    return IMAGES + String(uuid).replace(/-/g, "/") + "/" + dim + "x" + dim + ".jpg";
}

function firstArtist(o) {
    if (o.artist) return o.artist;
    if (o.artists && o.artists.length) return o.artists[0];
    return null;
}

// Search results/lists wrap items as {item: {...}} on some endpoints.
function unwrap(x) { return x && x.item ? x.item : x; }

// ------------------------------------------------- shapes the UI expects
// Same dictionaries the Python backend's handle_* functions produced.

function trackInfo(t) {
    t = unwrap(t);
    if (!t || t.id === undefined) return null;
    var a = firstArtist(t) || {};
    var al = t.album || {};
    return {
        trackid: String(t.id),
        title: String(t.title || ""),
        artist: String(a.name || ""),
        artistid: a.id !== undefined ? String(a.id) : "",
        album: String(al.title || ""),
        albumid: al.id !== undefined ? al.id : 0,
        duration: t.duration || 0,
        image: imageUrl(al.cover, 320),
        track_num: t.trackNumber || 0,
        type: "track"
    };
}

function albumInfo(a) {
    a = unwrap(a);
    if (!a || a.id === undefined) return null;
    var ar = firstArtist(a) || {};
    return {
        albumid: a.id,
        title: String(a.title || ""),
        artist: String(ar.name || ""),
        artistid: ar.id !== undefined ? String(ar.id) : "",
        image: imageUrl(a.cover, 320),
        duration: a.duration || 0,
        num_tracks: a.numberOfTracks || 0,
        year: a.releaseDate ? parseInt(String(a.releaseDate).substring(0, 4), 10) || 0 : 0,
        type: "album"
    };
}

function artistInfo(a, bio) {
    a = unwrap(a);
    if (!a || a.id === undefined) return null;
    return {
        artistid: String(a.id),
        name: String(a.name || ""),
        image: imageUrl(a.picture, 320),
        type: "artist",
        bio: bio || ""
    };
}

// Id of the logged-in user, so playlistInfo can tell the user's own playlists apart.
var ownerId = "";

function playlistInfo(p) {
    p = unwrap(p);
    if (!p || !p.uuid) return null;
    return {
        own: !!(ownerId && p.creator && String(p.creator.id) === ownerId),
        isPublic: !!p.publicPlaylist,
        playlistid: String(p.uuid),
        title: String(p.title || ""),
        image: imageUrl(p.squareImage || p.image, 320),
        duration: p.duration || 0,
        num_tracks: p.numberOfTracks || 0,
        description: p.description || "",
        type: "playlist"
    };
}

function mixInfo(m) {
    m = unwrap(m);
    if (!m || !m.id) return null;
    var img = "";
    if (m.images) {
        var s = m.images.SMALL || m.images.MEDIUM || m.images.LARGE;
        if (s && s.url) img = s.url;
    }
    return {
        mixid: String(m.id),
        title: String(m.title || ""),
        image: img,
        duration: 0,
        num_tracks: 0,
        description: m.subTitle || "",
        type: "mix"
    };
}

function videoInfo(v) {
    v = unwrap(v);
    if (!v || v.id === undefined) return null;
    var a = firstArtist(v);
    return {
        videoid: String(v.id),
        title: String(v.title || ""),
        artist: a ? String(a.name || "") : "",
        artistid: a && a.id !== undefined ? String(a.id) : "",
        album: v.album ? String(v.album.title || "") : "",
        albumid: v.album && v.album.id !== undefined ? v.album.id : 0,
        duration: v.duration || 0,
        image: v.imageId ? imageUrl(v.imageId, 320) : "",
        track_num: v.trackNumber || 0,
        type: "video"
    };
}

function mapList(items, fn) {
    var out = [], i, x;
    for (i = 0; i < (items ? items.length : 0); i++) {
        x = fn(items[i]);
        if (x) out.push(x);
    }
    return out;
}

// Page "modules" (pages/..., home feed) carry items whose kind comes from the
// module type (v1 pages) or from an explicit `type` (v2 home feed).
var V1_MODULE_KIND = {
    ALBUM_LIST: "album", ARTIST_LIST: "artist", PLAYLIST_LIST: "playlist",
    MIX_LIST: "mix", TRACK_LIST: "track", VIDEO_LIST: "video"
};

// -> {kind, info} or null
function classifyItem(item, moduleKind) {
    var kind = moduleKind;
    var obj = item;
    if (item && item.type && item.data) {           // v2 feed: {type, data}
        kind = String(item.type).toLowerCase();
        obj = item.data;
    } else if (item && item.item && item.type) {    // {type:"track", item:{...}}
        kind = String(item.type).toLowerCase();
        obj = item.item;
    }
    var info = null;
    if (kind === "album") info = albumInfo(obj);
    else if (kind === "artist") info = artistInfo(obj);
    else if (kind === "playlist") info = playlistInfo(obj);
    else if (kind === "mix") info = mixInfo(obj);
    else if (kind === "track") info = trackInfo(obj);
    return info ? { kind: kind, info: info } : null;
}

// ---------------------------------------------------------------- client

function Client(opts) {
    opts = opts || {};
    this.http = opts.http || xhrHttp;
    this.onEmail = opts.onEmail || function() {};   // (address) - the token answer names the account
    this.onToken = opts.onToken || function() {};   // (access, refresh, expiryEpoch)
    this.tokenType = "Bearer";
    this.accessToken = "";
    this.refreshToken = "";
    this.expiry = 0;                 // epoch seconds
    this.sessionId = "";
    this.countryCode = "";
    this.userId = "";
    this.locale = opts.locale || "en_US";
    this.quality = "HIGH";           // LOW | HIGH | LOSSLESS | HI_RES_LOSSLESS
    this.topTracks = 20;
    // Hi-Res comes as a DASH manifest. With this set it is handed out as a
    // `data:` URL (GStreamer's playbin3/dashdemux2 reads it, checked on Sailfish
    // OS 5.2); otherwise Hi-Res falls back to LOSSLESS.
    this.dashAsDataUrl = false;
    // Called when a refresh token is rejected during an ordinary request: the
    // session is gone and the user has to log in again.
    this.onSessionLost = opts.onSessionLost || function() {};
    this._deviceGen = 0;             // newest device-login run; older runs stop
    this._refreshing = null;
}

Client.prototype.setQuality = function(q) {
    var map = { LOW: "LOW", HIGH: "HIGH", LOSSLESS: "LOSSLESS", HI_RES: "HI_RES_LOSSLESS",
                HI_RES_LOSSLESS: "HI_RES_LOSSLESS", TEST: "LOW" };
    this.quality = map[q] || "HIGH";
};

Client.prototype.hasToken = function() { return !!this.accessToken; };

// ----- low-level request ------------------------------------------------

function mkErr(status, json, text) {
    var msg = "HTTP " + status;
    if (json) {
        if (json.userMessage) msg += ": " + json.userMessage;
        else if (json.error_description) msg += ": " + json.error_description;
        else if (json.errors && json.errors.length && json.errors[0].detail) msg += ": " + json.errors[0].detail;
        else if (json.status && json.subStatus !== undefined) msg += " (" + json.subStatus + ")";
    } else if (status === 0) {
        msg = "network error";
    }
    return { status: status, message: msg, body: json || text };
}

// The server refused the credentials (as opposed to: no network, 5xx, 429).
function isRejected(err) {
    return !!err && (err.status === 400 || err.status === 401 || err.status === 403);
}

// method, path relative to base; opts: {params, form, base}
Client.prototype.request = function(method, path, opts, cb, _retried) {
    var self = this;
    opts = opts || {};
    var params = {};
    var k;
    if (!opts.noDefaults) {
        if (this.sessionId) params.sessionId = this.sessionId;
        if (this.countryCode) params.countryCode = this.countryCode;
    }
    for (k in (opts.params || {})) {
        if (opts.params.hasOwnProperty(k) && opts.params[k] !== undefined && opts.params[k] !== null)
            params[k] = opts.params[k];
    }
    var url = (opts.base || API_V1) + path;
    var qs = formEncode(params);
    if (qs) url += (url.indexOf("?") < 0 ? "?" : "&") + qs;
    var headers = { "x-tidal-client-version": CLIENT_VERSION };
    for (k in (opts.headers || {})) if (opts.headers.hasOwnProperty(k)) headers[k] = opts.headers[k];
    if (this.accessToken) headers.authorization = this.tokenType + " " + this.accessToken;
    var body = null;
    if (opts.form) {
        headers["Content-Type"] = "application/x-www-form-urlencoded";
        body = formEncode(opts.form);
    }
    this.http(method, url, headers, body, function(status, json, text, hdr) {
        if (status >= 200 && status < 300) {
            // a GET without a readable body would crash every caller below
            if (method === "GET" && json === null) { cb(mkErr(status, null, "empty or unreadable response")); return; }
            cb(null, json, status, hdr || {});
            return;
        }
        // 401 usually means an expired token; "Asset is not ready for playback" is a
        // per-track refusal that a new token does not fix.
        var assetRefusal = json && /asset|playback/i.test(String(json.userMessage || ""));
        var expired = status === 401 && self.refreshToken && !_retried && !assetRefusal;
        if (expired) {
            self.refresh(function(err) {
                if (err) {
                    if (isRejected(err)) self.onSessionLost();
                    cb(mkErr(status, json, text));
                    return;
                }
                self.request(method, path, opts, cb, true);
            });
            return;
        }
        cb(mkErr(status, json, text));
    });
};

Client.prototype.get = function(path, params, cb, base) {
    this.request("GET", path, { params: params, base: base }, cb);
};

// Follows TIDAL paging until everything is collected (or `max` items).
// Handles both {items,totalNumberOfItems} lists and the `pagedList` of pages.
Client.prototype.getAll = function(path, params, cb, opts) {
    opts = opts || {};
    var self = this;
    var pageSize = opts.pageSize || 100;
    var max = opts.max || 100000;
    var all = [];
    function step(offset) {
        var p = {};
        var k;
        for (k in params) if (params.hasOwnProperty(k)) p[k] = params[k];
        p.limit = Math.min(pageSize, max - all.length);
        p.offset = offset;
        self.get(path, p, function(err, json) {
            if (err) { cb(err, all); return; }
            var items = (json && json.items) || [];
            var total = json && json.totalNumberOfItems !== undefined ? json.totalNumberOfItems : items.length;
            all = all.concat(items);
            if (items.length === 0 || all.length >= total || all.length >= max) cb(null, all);
            else step(offset + items.length);
        }, opts.base);
    }
    step(0);
};

// ----- login --------------------------------------------------------------

Client.prototype._storeToken = function(json) {
    this.accessToken = json.access_token;
    if (json.refresh_token) this.refreshToken = json.refresh_token;
    if (json.token_type) this.tokenType = json.token_type;
    this.expiry = nowSec() + (json.expires_in || 0);
    this.onToken(this.accessToken, this.refreshToken, String(this.expiry));
    if (json.user && json.user.email) { this.email = json.user.email; this.onEmail(this.email); }
};

// Renews the access token. Concurrent callers share one request.
Client.prototype.refresh = function(cb) {
    var self = this;
    if (!this.refreshToken) { cb({ status: 0, message: "no refresh token" }); return; }
    if (this._refreshing) { this._refreshing.push(cb); return; }
    this._refreshing = [cb];
    this.http("POST", AUTH + "token", { "Content-Type": "application/x-www-form-urlencoded" },
        formEncode({ grant_type: "refresh_token", refresh_token: this.refreshToken,
                     client_id: CLIENT_ID, client_secret: CLIENT_SECRET }),
        function(status, json, text) {
            var waiting = self._refreshing;
            self._refreshing = null;
            var err = null;
            if (status === 200 && json && json.access_token) self._storeToken(json);
            else err = mkErr(status, json, text);
            var i;
            for (i = 0; i < waiting.length; i++) waiting[i](err);
        });
};

// Renew when the token expires within `margin` seconds.
Client.prototype.checkSession = function(margin, cb) {
    cb = cb || function() {};
    if (!this.accessToken || !this.refreshToken) { cb(null); return; }
    if (this.expiry && this.expiry - nowSec() > margin) { cb(null); return; }
    this.refresh(cb);
};

// The account's address, for display only: not every token answer carries it.
Client.prototype._fetchEmail = function() {
    var self = this;
    if (this.email || !this.userId) return;
    this.request("GET", "users/" + this.userId, {}, function(err, json) {
        if (!err && json && json.email) { self.email = json.email; self.onEmail(json.email); }
    });
};

// Resume with stored tokens: renew if needed, then fetch session/country/user.
Client.prototype.loginWithToken = function(tokenType, access, refresh, expiry, cb) {
    var self = this;
    this.tokenType = tokenType || "Bearer";
    this.accessToken = access;
    this.refreshToken = refresh || "";
    this.expiry = parseInt(expiry, 10) || 0;
    function session() {
        self.request("GET", "sessions", { noDefaults: true }, function(err, json) {
            if (err) { cb(err); return; }
            self.sessionId = json.sessionId;
            self.countryCode = json.countryCode;
            self.userId = String(json.userId);
            ownerId = self.userId;
            self._fetchEmail();
            cb(null);
        });
    }
    if (this.expiry && this.expiry - nowSec() < 60 && this.refreshToken) {
        this.refresh(function(err) { if (err) cb(err); else session(); });
    } else {
        session();
    }
};

// Device authorization. onUrl(url) shows the link, done(err) fires once the
// user approved it (tokens are in the client then) or the code expired.
Client.prototype.deviceLogin = function(onUrl, done) {
    var self = this;
    var gen = ++this._deviceGen;     // a newer run (or clearSession) stops this one
    this.http("POST", AUTH + "device_authorization", { "Content-Type": "application/x-www-form-urlencoded" },
        formEncode({ client_id: CLIENT_ID, scope: SCOPE }), function(status, json, text) {
            if (gen !== self._deviceGen) return;
            if (status !== 200 || !json) { done(mkErr(status, json, text)); return; }
            onUrl(String(json.verificationUriComplete));
            var interval = (json.interval || 2) * 1000;
            var deadline = Date.now() + (json.expiresIn || 300) * 1000;
            self._pollDevice(json.deviceCode, interval, deadline, done, gen);
        });
};

Client.prototype._pollDevice = function(deviceCode, interval, deadline, done, gen) {
    var self = this;
    this.http("POST", AUTH + "token", { "Content-Type": "application/x-www-form-urlencoded" },
        formEncode({ client_id: CLIENT_ID, client_secret: CLIENT_SECRET, device_code: deviceCode,
                     grant_type: "urn:ietf:params:oauth:grant-type:device_code", scope: SCOPE }),
        function(status, json, text) {
            if (gen !== self._deviceGen) return;
            if (status === 200 && json && json.access_token) {
                self._storeToken(json);
                self.request("GET", "sessions", { noDefaults: true }, function(err, s) {
                    if (err) { done(err); return; }
                    self.sessionId = s.sessionId;
                    self.countryCode = s.countryCode;
                    self.userId = String(s.userId);
                    ownerId = self.userId;
                    self._fetchEmail();
                    done(null);
                });
                return;
            }
            if ((json && json.error === "expired_token") || Date.now() > deadline) {
                done({ status: status, message: "login link expired", body: json });
                return;
            }
            self._pollTimer(function() { self._pollDevice(deviceCode, interval, deadline, done, gen); }, interval);
        });
};

// Overridden by the QML wrapper (a Timer); setTimeout is not available in QML.
Client.prototype._pollTimer = function(fn, ms) {
    if (typeof setTimeout === "function") setTimeout(fn, ms);
    else throw new Error("no timer available");
};

Client.prototype.checkLogin = function(cb) {
    this.request("GET", "sessions", { noDefaults: true }, function(err) { cb(!err); });
};

// ----- catalogue ----------------------------------------------------------

Client.prototype.search = function(text, cb) {
    this.get("search", { query: text, limit: 50, offset: 0,
                         types: "ARTISTS,ALBUMS,TRACKS,VIDEOS,PLAYLISTS" }, function(err, j) {
        if (err) { cb(err); return; }
        function items(k) { return j[k] && j[k].items ? j[k].items : []; }
        cb(null, {
            tracks: mapList(items("tracks"), trackInfo),
            artists: mapList(items("artists"), function(x) { return artistInfo(x); }),
            albums: mapList(items("albums"), albumInfo),
            playlists: mapList(items("playlists"), playlistInfo),
            videos: mapList(items("videos"), videoInfo),
            mixes: []
        });
    });
};

Client.prototype.track = function(id, cb) {
    this.get("tracks/" + id, {}, function(err, j) { cb(err, err ? null : trackInfo(j)); });
};
Client.prototype.album = function(id, cb) {
    this.get("albums/" + id, {}, function(err, j) { cb(err, err ? null : albumInfo(j)); });
};
// Album review text; a 404 means there is no review, not an error.
// - Claude Generated
Client.prototype.albumReview = function(id, cb) {
    this.get("albums/" + id + "/review", {}, function(err, j) {
        if (err && err.status === 404) { cb(null, ""); return; }
        if (err) { cb(err); return; }
        cb(null, j && j.text ? String(j.text) : "");
    });
};
Client.prototype.playlist = function(id, cb) {
    this.get("playlists/" + id, {}, function(err, j) { cb(err, err ? null : playlistInfo(j)); });
};
// Basic data first, the biography is a second request (see artistBio).
Client.prototype.artistBasic = function(id, cb) {
    this.get("artists/" + id, {}, function(err, j) { cb(err, err ? null : artistInfo(j, "")); });
};
Client.prototype.artistBio = function(id, cb) {
    this.get("artists/" + id + "/bio", {}, function(err, b) { cb(err || !b ? "" : String(b.text || "")); });
};
// Both requests run in parallel.
Client.prototype.artist = function(id, cb) {
    var r = { info: null, err: null, bio: "", n: 0 };
    function fin() {
        if (++r.n < 2) return;
        if (r.err) { cb(r.err); return; }
        r.info.bio = r.bio;
        cb(null, r.info);
    }
    this.artistBasic(id, function(e, i) { r.err = e; r.info = i; fin(); });
    this.artistBio(id, function(b) { r.bio = b; fin(); });
};

Client.prototype.albumTracks = function(id, cb) {
    this.getAll("albums/" + id + "/tracks", {}, function(err, items) {
        cb(err, mapList(items, trackInfo));
    });
};
Client.prototype.playlistTracks = function(id, cb) {
    this.getAll("playlists/" + id + "/tracks", {}, function(err, items) {
        cb(err, mapList(items, trackInfo));
    });
};
Client.prototype.artistAlbums = function(id, cb) {
    this.getAll("artists/" + id + "/albums", {}, function(err, items) {
        cb(err, mapList(items, albumInfo));
    });
};
Client.prototype.artistTopTracks = function(id, cb) {
    this.get("artists/" + id + "/toptracks", { limit: this.topTracks, offset: 0 }, function(err, j) {
        cb(err, err ? null : mapList(j.items, trackInfo));
    });
};
// All tracks of an artist: the same popular-tracks endpoint, paged, capped.
// - Claude Generated
Client.prototype.artistAllTracks = function(id, cb) {
    this.getAll("artists/" + id + "/toptracks", {}, function(err, items) {
        cb(err, err ? null : mapList(items, trackInfo));
    }, { max: 500 });
};
Client.prototype.artistRadio = function(id, cb) {
    this.get("artists/" + id + "/radio", { limit: 100 }, function(err, j) {
        cb(err, err ? null : mapList(j.items, trackInfo));
    });
};
// 404 = the artist has no similar artists; reported as an empty list.
Client.prototype.similarArtists = function(id, cb) {
    this.getAll("artists/" + id + "/similar", {}, function(err, items) {
        if (err && err.status === 404) { cb(null, []); return; }
        cb(err, err ? null : mapList(items, function(x) { return artistInfo(x); }));
    });
};

Client.prototype.trackRadio = function(id, cb) {
    this.get("tracks/" + id + "/radio", { limit: 50 }, function(err, j) {
        cb(err, err ? null : mapList(j.items, trackInfo));
    });
};

// ----- keep playing after the queue --------------------------------------------
// Tracks to continue a queue with. spec: {
//   kinds:   ["radio","similar","albums","stations","playlists","suggestions"]
//   weights: {kind: share}  optional; kinds with 0 are left out, the rest come in shares
//   seed:    {trackid, artistid, albumid}   the track the queue ended on
//   exclude: {trackid: true, ...}           what must not come again
//   count:   how many tracks at most (default 15)
//   shuffle: mix the result
// }
// Sources are tried in random order until one gives tracks that are new;
// cb(err, tracks, kindUsed). `rnd` is injectable for tests (default Math.random).
var CONTINUE_KINDS = ["radio", "similar", "albums", "stations", "playlists", "suggestions"];

function pickRandom(list, rnd) {
    return list.length ? list[Math.floor(rnd() * list.length) % list.length] : null;
}

function shuffled(list, rnd) {
    var a = list.slice(), i, j, t;
    for (i = a.length - 1; i > 0; i--) {
        j = Math.floor(rnd() * (i + 1));
        t = a[i]; a[i] = a[j]; a[j] = t;
    }
    return a;
}

// Random order in which the heavier a kind's share, the earlier it tends to come.
function weightedOrder(kinds, weights, rnd) {
    var left = kinds.slice(), out = [];
    while (left.length) {
        var total = 0, i;
        for (i = 0; i < left.length; i++) total += weights[left[i]];
        var r = rnd() * total, acc = 0, pick = left.length - 1;
        for (i = 0; i < left.length; i++) {
            acc += weights[left[i]];
            if (r < acc) { pick = i; break; }
        }
        out.push(left.splice(pick, 1)[0]);
    }
    return out;
}

Client.prototype._continuationTracks = function(kind, seed, rnd, cb) {
    var self = this;
    function fromEntry(e) {
        if (!e) { cb(null, []); return; }
        if (e.kind === "mix") self.mix(e.info.mixid, function(err, m) { cb(err, m ? m.tracks : []); });
        else if (e.kind === "playlist") self.playlistTracks(e.info.playlistid, cb);
        else if (e.kind === "album") self.albumTracks(e.info.albumid, cb);
        else cb(null, []);
    }
    if (kind === "radio") {
        if (!seed.trackid) { cb(null, []); return; }
        this.trackRadio(seed.trackid, cb);
    } else if (kind === "similar") {
        if (!seed.artistid) { cb(null, []); return; }
        this.similarArtists(seed.artistid, function(err, artists) {
            if (err) { cb(err); return; }
            var a = pickRandom(artists || [], rnd);
            if (!a) { cb(null, []); return; }
            self.artistTopTracks(a.artistid, cb);
        });
    } else if (kind === "albums") {
        if (!seed.artistid) { cb(null, []); return; }
        this.artistAlbums(seed.artistid, function(err, albums) {
            if (err) { cb(err); return; }
            var others = [], i;
            for (i = 0; i < (albums || []).length; i++)
                if (String(albums[i].albumid) !== String(seed.albumid)) others.push(albums[i]);
            var al = pickRandom(others, rnd);
            if (!al) { cb(null, []); return; }
            self.albumTracks(al.albumid, cb);
        });
    } else if (kind === "stations") {
        this.pageItems("pages/SUGGESTED_RADIOS_MIXES/view-all", {}, function(err, entries) {
            if (err) { cb(err); return; }
            var mixes = [], i;
            for (i = 0; i < (entries || []).length; i++) if (entries[i].kind === "mix") mixes.push(entries[i]);
            fromEntry(pickRandom(mixes, rnd));
        });
    } else if (kind === "playlists") {
        this.userPlaylists(function(err, lists) {
            if (err) { cb(err); return; }
            var usable = [], i;
            for (i = 0; i < (lists || []).length; i++) if (lists[i].num_tracks > 0) usable.push(lists[i]);
            var p = pickRandom(usable, rnd);
            fromEntry(p ? { kind: "playlist", info: p } : null);
        });
    } else if (kind === "suggestions") {
        this.homeItems(function(err, entries) {
            if (err) { cb(err); return; }
            var usable = [], i;
            for (i = 0; i < (entries || []).length; i++) {
                var k = entries[i].kind;
                if (k === "mix" || k === "playlist" || k === "album") usable.push(entries[i]);
            }
            fromEntry(pickRandom(usable, rnd));
        });
    } else {
        cb(null, []);
    }
};

Client.prototype.continuation = function(spec, cb, rnd) {
    var self = this;
    rnd = rnd || Math.random;
    var seed = spec.seed || {}, exclude = spec.exclude || {}, count = spec.count || 15;
    var kinds = [], i;
    var weights = spec.weights || null;      // {kind: share}; without it all kinds count the same
    for (i = 0; i < (spec.kinds || []).length; i++)
        if (CONTINUE_KINDS.indexOf(spec.kinds[i]) >= 0 && (!weights || weights[spec.kinds[i]] > 0))
            kinds.push(spec.kinds[i]);
    if (!kinds.length) { cb(null, [], ""); return; }
    kinds = weights ? weightedOrder(kinds, weights, rnd) : shuffled(kinds, rnd);
    var attempt = 0, lastErr = null;
    function next() {
        if (attempt >= kinds.length || attempt >= 3) { cb(lastErr, [], ""); return; }
        var kind = kinds[attempt++];
        self._continuationTracks(kind, seed, rnd, function(err, tracks) {
            if (err) lastErr = err;
            var fresh = [], seen = {}, k;
            for (k = 0; k < (tracks || []).length; k++) {
                var id = String(tracks[k].trackid);
                if (exclude[id] || seen[id]) continue;
                seen[id] = true;
                fresh.push(tracks[k]);
            }
            if (!fresh.length) { next(); return; }
            if (spec.shuffle) fresh = shuffled(fresh, rnd);
            cb(null, fresh.slice(0, count), kind);
        });
    }
    next();
};

// Stream URL of a track: result {url}. Hi-Res (HI_RES_LOSSLESS) arrives as a
// DASH manifest -> data: URL when `dashAsDataUrl` is set; in every other case
// (not enabled, manifest request failed) the LOSSLESS URL is used instead.
Client.prototype.trackStream = function(id, cb) {
    var self = this;
    function plain(quality) {
        self.get("tracks/" + id + "/urlpostpaywall", { urlusagemode: "STREAM",
            audioquality: quality, assetpresentation: "FULL" }, function(err, j) {
            if (err) { cb(err); return; }
            if (!j.urls || !j.urls.length) { cb({ status: 0, message: "no stream URL" }); return; }
            cb(null, { url: j.urls[0] });
        });
    }
    var hiRes = this.quality === "HI_RES_LOSSLESS";
    if (!hiRes) { plain(this.quality); return; }
    if (!this.dashAsDataUrl) { plain("LOSSLESS"); return; }
    this.get("tracks/" + id + "/playbackinfopostpaywall", { audioquality: "HI_RES_LOSSLESS",
        playbackmode: "STREAM", assetpresentation: "FULL", immersiveaudio: "false" }, function(err, j) {
        if (err || !j || !j.manifest) { plain("LOSSLESS"); return; }
        var m = b64decode(j.manifest);
        if (String(j.manifestMimeType).indexOf("tidal.bts") >= 0) {      // not a Hi-Res track
            var bts = null;
            try { bts = JSON.parse(m); } catch (e) { bts = null; }
            if (bts && bts.urls && bts.urls.length) { cb(null, { url: bts.urls[0] }); return; }
            plain("LOSSLESS");
        } else {
            // the server already sends the manifest base64 encoded: pass it on unchanged
            cb(null, { url: "data:application/dash+xml;base64," + String(j.manifest).replace(/\s+/g, ""), hiRes: true });
        }
    });
};

// ----- mixes and pages --------------------------------------------------------

function pageParams() { return { deviceType: "BROWSER", locale: "en_US", platform: "WEB" }; }

// Flat list of {kind, info} out of a v1 page (rows -> modules -> pagedList).
// pagedList items beyond the inline ones are fetched through dataApiPath.
Client.prototype.pageItems = function(path, extra, cb) {
    var self = this;
    var params = pageParams();
    var k;
    for (k in extra) if (extra.hasOwnProperty(k)) params[k] = extra[k];
    this.get(path, params, function(err, page) {
        if (err) { cb(err); return; }
        var out = [], pending = 0, failed = null;
        function finish() { if (pending === 0) cb(failed, out); }
        var r, m, mod, rows = page.rows || [];
        for (r = 0; r < rows.length; r++) {
            var mods = rows[r].modules || [];
            for (m = 0; m < mods.length; m++) {
                mod = mods[m];
                var kind = V1_MODULE_KIND[mod.type];
                if (!kind || !mod.pagedList) continue;
                var pl = mod.pagedList, items = pl.items || [];
                (function(kind, pl, items) {
                    var i, c;
                    for (i = 0; i < items.length; i++) {
                        c = classifyItem(items[i], kind);
                        if (c) out.push(c);
                    }
                    var total = pl.totalNumberOfItems || items.length;
                    if (items.length < total && pl.dataApiPath) {
                        pending++;
                        self.getAll(pl.dataApiPath.split("?")[0], {}, function(e2, more) {
                            if (!e2) {
                                var j, cc;
                                for (j = items.length; j < more.length; j++) {
                                    cc = classifyItem(more[j], kind);
                                    if (cc) out.push(cc);
                                }
                            } else failed = failed || e2;
                            pending--; finish();
                        }, { base: API_V1 });
                    }
                })(kind, pl, items);
            }
        }
        finish();
    });
};

Client.prototype.mix = function(id, cb) {
    this.get("pages/mix", { mixId: id, deviceType: "BROWSER", locale: "en_US" }, function(err, page) {
        if (err) { cb(err); return; }
        var info = null, tracks = [], rows = page.rows || [], r, m, mods, mod, i;
        for (r = 0; r < rows.length; r++) {
            mods = rows[r].modules || [];
            for (m = 0; m < mods.length; m++) {
                mod = mods[m];
                if (mod.type === "MIX_HEADER" && mod.mix) info = mixInfo(mod.mix);
                if (mod.type === "TRACK_LIST" && mod.pagedList) {
                    for (i = 0; i < (mod.pagedList.items || []).length; i++) {
                        var t = trackInfo(mod.pagedList.items[i]);
                        if (t) tracks.push(t);
                    }
                }
            }
        }
        if (info) info.num_tracks = tracks.length;
        cb(null, { info: info, tracks: tracks });
    });
};

// v2 home feed -> flat {kind, info} list of the first module with usable items.
Client.prototype.homeItems = function(cb) {
    this.get("home/feed/static", pageParams(), function(err, j) {
        if (err) { cb(err); return; }
        var mods = j.items || [], i, k, out;
        for (i = 0; i < mods.length; i++) {
            out = [];
            for (k = 0; k < (mods[i].items || []).length; k++) {
                var c = classifyItem(mods[i].items[k], null);
                if (c) out.push(c);
            }
            if (out.length) { cb(null, out); return; }
        }
        cb(null, []);
    }, API_V2);
};

// ----- user ---------------------------------------------------------------------

Client.prototype.userPlaylists = function(cb) {
    this.getAll("users/" + this.userId + "/playlists", {}, function(err, items) {
        cb(err, mapList(items, playlistInfo));
    });
};
Client.prototype.favorites = function(kind, cb) {      // kind: tracks | albums | artists | videos
    var fn = kind === "tracks" ? trackInfo : kind === "albums" ? albumInfo
           : kind === "videos" ? videoInfo : function(x) { return artistInfo(x); };
    this.getAll("users/" + this.userId + "/favorites/" + kind, {}, function(err, items) {
        cb(err, mapList(items, fn));
    });
};

// kind: album | artist | track | video | playlist. Resolves true when the server accepted it.
Client.prototype.setFavorite = function(kind, id, status, cb) {
    var uid = this.userId;
    if (kind === "playlist") {
        if (status) {
            this.request("PUT", "my-collection/playlists/folders/add-favorites",
                { base: API_V2, params: { folderId: "root", uuids: id } }, function(err) { cb(err, !err); });
        } else {
            this.request("PUT", "my-collection/playlists/folders/remove",
                { base: API_V2, params: { trns: "trn:playlist:" + id } }, function(err) { cb(err, !err); });
        }
        return;
    }
    var plural = kind + "s";
    if (status) {
        var form = {};
        form[kind + (kind === "video" ? "Ids" : "Id")] = id;
        this.request("POST", "users/" + uid + "/favorites/" + plural, { form: form },
            function(err) { cb(err, !err); });
    } else {
        this.request("DELETE", "users/" + uid + "/favorites/" + plural + "/" + id, {},
            function(err) { cb(err, !err); });
    }
};

// ----- playlist editing -----------------------------------------------------------
// Edits of an existing playlist must carry the playlist's current ETag as
// If-None-Match, so each one first reads the playlist (GET playlists/<id>).

// Creates an empty playlist in the root folder -> playlist info.
Client.prototype.createPlaylist = function(title, description, cb) {
    this.request("PUT", "my-collection/playlists/folders/create-playlist", { base: API_V2,
        params: { name: title, description: description || "", folderId: "root" } },
        function(err, j) {
            if (err) { cb(err); return; }
            var info = j && j.data && j.data.uuid ? playlistInfo(j.data) : null;
            if (!info) { cb({ status: 0, message: "playlist missing in create response" }); return; }
            cb(null, info);
        });
};

Client.prototype._playlistState = function(id, cb) {
    this.request("GET", "playlists/" + id, {}, function(err, j, st, hdr) {
        if (err) { cb(err); return; }
        cb(null, { etag: hdr.etag, count: j.numberOfTracks || 0, json: j });
    });
};

function etagHeaders(state) { return state.etag ? { "If-None-Match": state.etag } : {}; }

// Empty/undefined title or description keeps the current value.
Client.prototype.editPlaylist = function(id, title, description, cb) {
    var self = this;
    this._playlistState(id, function(err, st) {
        if (err) { cb(err); return; }
        self.request("POST", "playlists/" + id, { form: {
            title: title || st.json.title, description: description !== undefined && description !== null
                ? description : (st.json.description || "") } }, function(e2) { cb(e2, !e2); });
    });
};

// position < 0 appends. Resolves the ids the server actually added (dupes are skipped).
Client.prototype.addToPlaylist = function(id, trackIds, allowDuplicates, position, cb) {
    var self = this;
    this._playlistState(id, function(err, st) {
        if (err) { cb(err); return; }
        var at = position === undefined || position < 0 || position > st.count ? st.count : position;
        self.request("POST", "playlists/" + id + "/items", {
            params: { limit: 100 }, headers: etagHeaders(st),
            form: { onArtifactNotFound: "SKIP", trackIds: trackIds.join(","), toIndex: at,
                    onDupes: allowDuplicates ? "ADD" : "SKIP" } },
            function(e2, j) { cb(e2, e2 ? null : ((j && j.addedItemIds) || [])); });
    });
};

// indices are 0-based positions in the playlist.
Client.prototype.removeFromPlaylist = function(id, indices, cb) {
    var self = this;
    this._playlistState(id, function(err, st) {
        if (err) { cb(err); return; }
        self.request("DELETE", "playlists/" + id + "/items/" + indices.join(","),
            { headers: etagHeaders(st) }, function(e2) { cb(e2, !e2); });
    });
};

// Removes every occurrence of the given track ids. Positions count every item of the playlist
// (videos too), so they are taken from /items, not from /tracks. The ETag is read first and
// sent with the delete: if the playlist changes in between, the server refuses the write.
Client.prototype.removeTracksFromPlaylist = function(id, trackIds, cb) {
    var self = this;
    this._playlistState(id, function(err, st) {
        if (err) { cb(err); return; }
        self.getAll("playlists/" + id + "/items", {}, function(e2, items) {
            if (e2) { cb(e2); return; }
            var wanted = {}, idx = [], i, it;
            for (i = 0; i < trackIds.length; i++) wanted[String(trackIds[i])] = true;
            for (i = 0; i < items.length; i++) {
                it = items[i];
                if (it && String(it.type).toLowerCase() === "track" && it.item && wanted[String(it.item.id)])
                    idx.push(i);
            }
            if (!idx.length) { cb(null, false); return; }
            self.request("DELETE", "playlists/" + id + "/items/" + idx.join(","),
                { headers: etagHeaders(st) }, function(e3) { cb(e3, !e3); });
        });
    });
};

// Moves the items at `indices` so they start at `position`.
Client.prototype.moveInPlaylist = function(id, indices, position, cb) {
    var self = this;
    this._playlistState(id, function(err, st) {
        if (err) { cb(err); return; }
        var to = position < 0 || position >= st.count ? st.count : position;
        self.request("POST", "playlists/" + id + "/items/" + indices.join(","),
            { headers: etagHeaders(st), form: { toIndex: to } }, function(e2) { cb(e2, !e2); });
    });
};

Client.prototype.deletePlaylist = function(id, cb) {
    this.request("DELETE", "playlists/" + id, {}, function(err) { cb(err, !err); });
};

Client.prototype.setPlaylistPublic = function(id, isPublic, cb) {
    this.request("PUT", "playlists/" + id + (isPublic ? "/set-public" : "/set-private"),
        { base: API_V2 }, function(err) { cb(err, !err); });
};

// ----- lyrics -----------------------------------------------------------------------

// -> {text, subtitles (LRC with timestamps), provider, rightToLeft}; 404 -> null
Client.prototype.lyrics = function(trackId, cb) {
    this.get("tracks/" + trackId + "/lyrics", {}, function(err, j) {
        if (err && err.status === 404) { cb(null, null); return; }
        if (err) { cb(err); return; }
        cb(null, { trackid: String(trackId), text: j.lyrics || "", subtitles: j.subtitles || "",
                   provider: j.lyricsProvider || "", rightToLeft: !!j.isRightToLeft });
    });
};

// ----- videos -----------------------------------------------------------------------------

Client.prototype.video = function(id, cb) {
    this.get("videos/" + id, {}, function(err, j) { cb(err, err ? null : videoInfo(j)); });
};
Client.prototype.artistVideos = function(id, cb) {
    this.getAll("artists/" + id + "/videos", {}, function(err, items) { cb(err, mapList(items, videoInfo)); });
};
// HLS (.m3u8) stream URL. quality: HIGH | MEDIUM | LOW | AUDIO_ONLY
Client.prototype.videoStream = function(id, quality, cb) {
    this.get("videos/" + id + "/urlpostpaywall", { urlusagemode: "STREAM",
        videoquality: quality || "HIGH", assetpresentation: "FULL" }, function(err, j) {
        if (err) { cb(err); return; }
        if (!j.urls || !j.urls.length) { cb({ status: 0, message: "no video URL" }); return; }
        cb(null, { url: j.urls[0] });
    });
};
