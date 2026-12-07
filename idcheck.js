/* GearLink ID pre-check.
   Runs entirely on the phone that opens it. Photos are never sent to an AI company; only the open-source
   libraries (Tesseract.js for reading text, face-api for faces) are downloaded once from the jsDelivr CDN.
   It is a helper for the human reviewer. It never approves or rejects anyone by itself. */
(function () {
  'use strict';
  const CDN = {
    tess: 'https://cdn.jsdelivr.net/npm/tesseract.js@5.1.1/dist/tesseract.min.js',
    face: 'https://cdn.jsdelivr.net/npm/@vladmandic/face-api@1.7.13/dist/face-api.js',
    models: 'https://cdn.jsdelivr.net/npm/@vladmandic/face-api@1.7.13/model/'
  };

  /* ---------------- small helpers ---------------- */
  const loadScript = (src, glob) => new Promise((res, rej) => {
    if (glob && window[glob]) return res();
    const s = document.createElement('script');
    s.src = src; s.crossOrigin = 'anonymous';
    s.onload = () => (glob && !window[glob] ? rej(new Error('Library did not start')) : res());
    s.onerror = () => rej(new Error('Could not download a checking library. Check your connection.'));
    document.head.appendChild(s);
  });
  const loadImg = src => new Promise((res, rej) => {
    const i = new Image(); i.crossOrigin = 'anonymous';
    i.onload = () => res(i); i.onerror = () => rej(new Error('Could not open the photo'));
    i.src = src;
  });
  const canvasOf = (img, maxW) => {
    const k = Math.min(1, maxW / img.naturalWidth), c = document.createElement('canvas');
    c.width = Math.max(1, Math.round(img.naturalWidth * k)); c.height = Math.max(1, Math.round(img.naturalHeight * k));
    c.getContext('2d', { willReadFrequently: true }).drawImage(img, 0, 0, c.width, c.height);
    return c;
  };

  /* ---------------- 1. photo quality: blur, light, glare, size ---------------- */
  function measure(c, box) {
    const x = Math.floor(c.width * box.x), y = Math.floor(c.height * box.y), w = Math.max(3, Math.floor(c.width * box.w)), h = Math.max(3, Math.floor(c.height * box.h));
    const d = c.getContext('2d', { willReadFrequently: true }).getImageData(x, y, w, h).data, g = new Float32Array(w * h);
    let sum = 0, glare = 0;
    for (let i = 0, p = 0; i < d.length; i += 4, p++) {
      const v = 0.299 * d[i] + 0.587 * d[i + 1] + 0.114 * d[i + 2]; g[p] = v; sum += v; if (v >= 250) glare++;
    }
    let s = 0, s2 = 0, n = 0;
    for (let j = 1; j < h - 1; j++) for (let i = 1; i < w - 1; i++) {
      const p = j * w + i, l = 4 * g[p] - g[p - 1] - g[p + 1] - g[p - w] - g[p + w];
      s += l; s2 += l * l; n++;
    }
    const mean = s / n;
    return { blur: s2 / n - mean * mean, bright: sum / g.length, glare: glare / g.length };
  }
  async function quality(src, opt) {
    opt = opt || {};
    const img = await loadImg(src), c = canvasOf(img, 640);
    const m = measure(c, opt.selfie ? { x: .15, y: .1, w: .7, h: .8 } : { x: .04, y: .04, w: .92, h: .92 });
    const flags = [], big = Math.max(img.naturalWidth, img.naturalHeight);
    if (m.blur < 25) flags.push('blurry'); else if (m.blur < 60) flags.push('soft');
    if (m.bright < 55) flags.push('dark'); else if (m.bright > 215) flags.push('bright');
    if (m.glare > 0.08) flags.push('glare');
    if (big < 700) flags.push('small');
    return { blur: +m.blur.toFixed(1), bright: Math.round(m.bright), glare: +m.glare.toFixed(3), w: img.naturalWidth, h: img.naturalHeight, flags };
  }
  const FLAG_TEXT = {
    blurry: 'looks blurry. Hold the phone steady and retake it',
    soft: 'is a little soft. A sharper photo is better',
    dark: 'is too dark. Move to better light',
    bright: 'is too bright. Move out of direct light',
    glare: 'has glare. Tilt the card slightly to remove the shine',
    small: 'is small. Move closer so it fills the frame'
  };

  /* ---------------- 2. MRZ (the 3 machine lines on the back of the ID, ICAO 9303 TD1) ---------------- */
  const cval = ch => ch === '<' ? 0 : (ch >= '0' && ch <= '9') ? +ch : (ch >= 'A' && ch <= 'Z') ? ch.charCodeAt(0) - 55 : NaN;
  function chkDigit(s) { const w = [7, 3, 1]; let t = 0; for (let i = 0; i < s.length; i++) { const v = cval(s[i]); if (isNaN(v)) return NaN; t += v * w[i % 3]; } return t % 10; }
  const digitOf = ch => ch === '<' ? 0 : (ch >= '0' && ch <= '9') ? +ch : NaN;
  const D = { O: '0', Q: '0', D: '0', I: '1', L: '1', Z: '2', S: '5', G: '6', T: '7', B: '8' };
  const fixDigits = (s) => s.replace(/[A-Z]/g, c => D[c] || c);

  function normaliseMRZ(text) {
    const raw = String(text || '').toUpperCase().replace(/[«‹]/g, '<').split(/\r?\n/)
      .map(l => l.replace(/\s+/g, '').replace(/[^A-Z0-9<]/g, '')).filter(l => l.length >= 24);
    if (raw.length < 3) return null;
    let start = raw.findIndex(l => /^I[D<O0]/.test(l)); if (start < 0) start = 0;
    let L = raw.slice(start, start + 3); if (L.length < 3) L = raw.slice(-3);
    return L.map((l, i) => {
      if (l.length > 30) l = l.slice(0, 30); while (l.length < 30) l += '<';
      return l;
    });
  }
  function parseTD1(L) {
    let l1 = L[0], l2 = L[1], l3 = L[2];
    // numeric fields can only hold digits: undo common OCR letter/digit mix-ups there
    l2 = fixDigits(l2.slice(0, 7)) + l2[7] + fixDigits(l2.slice(8, 15)) + l2.slice(15, 29) + fixDigits(l2.slice(29));
    l1 = l1.slice(0, 14) + fixDigits(l1[14]) + l1.slice(15);
    l3 = l3.replace(/[KCLEX]{3,}$/, m => '<'.repeat(m.length));
    const calc = (a, b) => {
      const comp = a.slice(5, 30) + b.slice(0, 7) + b.slice(8, 15) + b.slice(18, 29);
      return { doc: chkDigit(a.slice(5, 14)) === digitOf(a[14]), dob: chkDigit(b.slice(0, 6)) === digitOf(b[6]), exp: chkDigit(b.slice(8, 14)) === digitOf(b[14]), all: chkDigit(comp) === digitOf(b[29]) };
    };
    let checks = calc(l1, l2);
    // the card number and the second optional field are digits on Ugandan cards: try them as digits if a check fails
    if (!checks.doc || !checks.all) {
      const a2 = l1.slice(0, 5) + fixDigits(l1.slice(5, 14)) + l1.slice(14), b2 = l2.slice(0, 18) + fixDigits(l2.slice(18, 29)) + l2.slice(29), c2 = calc(a2, b2);
      const score = c => Object.values(c).filter(Boolean).length;
      if (score(c2) > score(checks)) { l1 = a2; l2 = b2; checks = c2; }
    }
    const doc = l1.slice(5, 14), nin = l1.slice(15, 30).replace(/<+$/, '');
    const dob = l2.slice(0, 6), exp = l2.slice(8, 14), sex = l2[7], nat = l2.slice(15, 18);
    let parts = l3.replace(/<+$/, '').split('<<'), lowConf = false;
    if (parts.length < 2) { const m = l3.replace(/<+$/, '').match(/^(.+?)(?:[KCLE]{2}|<)(.{2,})$/); if (m) { parts = [m[1], m[2]]; lowConf = true; } }
    const surname = (parts[0] || '').replace(/</g, ' ').trim(), given = (parts.slice(1).join(' ') || '').replace(/</g, ' ').trim();
    return { l1, l2, l3, doc, nin, dob, exp, sex, nat, surname, given, checks, lowConf, isID: /^I/.test(l1) };
  }
  function mrzDate(yymmdd, kind) {
    if (!/^\d{6}$/.test(yymmdd)) return null;
    const yy = +yymmdd.slice(0, 2), mm = +yymmdd.slice(2, 4), dd = +yymmdd.slice(4, 6);
    if (mm < 1 || mm > 12 || dd < 1 || dd > 31) return null;
    const now = new Date(); let year = 2000 + yy;
    if (kind === 'dob' && year > now.getFullYear()) year -= 100;
    return new Date(Date.UTC(year, mm - 1, dd));
  }

  /* ---------------- 3. names ---------------- */
  const lev = (a, b) => { const m = [...Array(b.length + 1).keys()]; for (let i = 1; i <= a.length; i++) { let p = m[0]; m[0] = i; for (let j = 1; j <= b.length; j++) { const t = m[j]; m[j] = Math.min(m[j] + 1, m[j - 1] + 1, p + (a[i - 1] === b[j - 1] ? 0 : 1)); p = t; } } return m[b.length]; };
  const toks = s => String(s || '').toUpperCase().replace(/[^A-Z\s]/g, ' ').split(/\s+/).filter(t => t.length > 1);
  function nameMatch(a, b) {
    const A = toks(a), B = toks(b); if (!A.length || !B.length) return 0;
    let hit = 0; for (const t of A) if (B.some(u => u === t || (t.length >= 5 && lev(t, u) <= 1))) hit++;
    return hit / A.length;
  }

  /* ---------------- 4. front-of-card text ---------------- */
  function parseFront(text) {
    const T = String(text || '').toUpperCase(), flat = T.replace(/[^A-Z0-9\n .\/-]/g, ' ');
    const nin = (T.replace(/\s+/g, '').match(/[A-Z]{2}\d{8}[A-Z0-9]{4}/) || [])[0] || null;
    const dates = (flat.match(/\b\d{2}[.\/-]\d{2}[.\/-]\d{4}\b/g) || []).map(s => { const [d, m, y] = s.split(/[.\/-]/); return { s, t: Date.UTC(+y, +m - 1, +d) }; }).sort((a, b) => a.t - b.t);
    const card = (flat.match(/\b\d{9}\b/) || [])[0] || null;
    return { text: T, nin, dates, card };
  }

  /* ---------------- 5. faces ---------------- */
  let faceReady = null;
  async function loadFace(progress) {
    if (faceReady) return faceReady;
    faceReady = (async () => {
      progress && progress('Loading the face checker (first time only)...');
      await loadScript(CDN.face, 'faceapi');
      const f = window.faceapi;
      await Promise.all([f.nets.tinyFaceDetector.loadFromUri(CDN.models), f.nets.faceLandmark68Net.loadFromUri(CDN.models), f.nets.faceRecognitionNet.loadFromUri(CDN.models)]);
      return f;
    })().catch(e => { faceReady = null; throw e; });
    return faceReady;
  }
  async function detect(f, img, min) {
    const c = canvasOf(img, 1000);
    const opts = new f.TinyFaceDetectorOptions({ inputSize: 608, scoreThreshold: min || 0.3 });
    const r = await f.detectAllFaces(c, opts).withFaceLandmarks().withFaceDescriptors();
    return r.map(x => ({ area: x.detection.box.width * x.detection.box.height, score: x.detection.score, d: x.descriptor })).sort((a, b) => b.area - a.area);
  }
  const euclid = (a, b) => { let s = 0; for (let i = 0; i < a.length; i++) { const d = a[i] - b[i]; s += d * d; } return Math.sqrt(s); };

  /* ---------------- 6. text reading ---------------- */
  let tessReady = null;
  const loadTess = progress => tessReady || (tessReady = (progress && progress('Loading the text reader (first time only)...'), loadScript(CDN.tess, 'Tesseract')).catch(e => { tessReady = null; throw e; }));
  async function ocr(canvas, opts) {
    const w = await window.Tesseract.createWorker('eng');
    try {
      if (opts && opts.mrz) await w.setParameters({ tessedit_char_whitelist: 'ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789<', tessedit_pageseg_mode: '6' });
      const r = await w.recognize(canvas); return (r && r.data && r.data.text) || '';
    } finally { try { await w.terminate(); } catch (e) { } }
  }
  function prep(img, crop, width) {
    const sy = Math.floor(img.naturalHeight * crop), sh = img.naturalHeight - sy, k = width / img.naturalWidth;
    const c = document.createElement('canvas'); c.width = width; c.height = Math.round(sh * k);
    const x = c.getContext('2d', { willReadFrequently: true }); x.drawImage(img, 0, sy, img.naturalWidth, sh, 0, 0, c.width, c.height);
    const id = x.getImageData(0, 0, c.width, c.height), d = id.data; let lo = 255, hi = 0;
    for (let i = 0; i < d.length; i += 4) { const v = 0.299 * d[i] + 0.587 * d[i + 1] + 0.114 * d[i + 2]; d[i] = v; if (v < lo) lo = v; if (v > hi) hi = v; }
    const sc = 255 / Math.max(1, hi - lo);
    for (let i = 0; i < d.length; i += 4) { const v = Math.max(0, Math.min(255, (d[i] - lo) * sc)); d[i] = d[i + 1] = d[i + 2] = v; }
    x.putImageData(id, 0, 0); return c;
  }

  /* ---------------- 7. the whole check ---------------- */
  async function analyze(inp, progress) {
    const items = [], say = t => progress && progress(t);
    const add = (s, t, d) => items.push({ s, t, d: d || '' });
    const imgs = {};
    for (const k of ['front', 'back', 'selfie']) { try { imgs[k] = await loadImg(inp[k]); } catch (e) { add('bad', 'Could not open the ' + k + ' photo', e.message); } }

    // quality
    say('Checking photo sharpness and light...');
    for (const [k, label] of [['front', 'ID front'], ['back', 'ID back'], ['selfie', 'Selfie']]) {
      if (!imgs[k]) continue;
      try {
        const q = await quality(inp[k], { selfie: k === 'selfie' });
        const bad = q.flags.includes('blurry') || q.flags.includes('dark'), warn = q.flags.length > 0;
        add(bad ? 'bad' : warn ? 'warn' : 'ok', label + ' photo quality',
          warn ? 'Photo ' + q.flags.map(f => FLAG_TEXT[f]).join('; ') + '. (sharpness ' + q.blur + ')' : 'Sharp and well lit (sharpness ' + q.blur + ').');
      } catch (e) { add('warn', label + ' photo quality', 'Could not measure: ' + e.message); }
    }

    // MRZ
    let mrz = null;
    if (imgs.back) {
      try {
        await loadTess(progress);
        say('Reading the machine-readable lines on the back...');
        let L = normaliseMRZ(await ocr(prep(imgs.back, 0.5, 1600), { mrz: true }));
        if (!L) { say('Trying the whole back of the ID...'); L = normaliseMRZ(await ocr(prep(imgs.back, 0, 1600), { mrz: true })); }
        if (!L) add('warn', 'Machine-readable lines (MRZ)', 'Could not read the 3 lines at the bottom of the back. Retake the back in good light, or check by eye.');
        else {
          mrz = parseTD1(L);
          const sure = Object.values(mrz.checks).every(Boolean), BAD = sure ? 'bad' : 'warn';
          const failed = Object.entries(mrz.checks).filter(([, v]) => !v).map(([k]) => ({ doc: 'document number', dob: 'date of birth', exp: 'expiry date', all: 'whole line' }[k]));
          if (!mrz.isID) add('warn', 'MRZ type', 'The first line does not start like an ID card (expected "ID"). It may be misread.');
          if (!failed.length) add('ok', 'MRZ check digits are valid', 'All 4 check digits add up. This is hard to fake by hand.');
          else if (failed.length >= 3) add('warn', 'MRZ check digits', 'Most check digits fail (' + failed.join(', ') + '). Often this is just a misread. Retake the back, or check by eye.');
          else add('bad', 'MRZ check digit failed', 'Failed: ' + failed.join(', ') + '. The printed numbers may be altered, or the text was misread.');
          if (mrz.nat && mrz.nat !== 'UGA') add('warn', 'Nationality in MRZ', 'Reads "' + mrz.nat + '", not UGA.');
          const exp = mrzDate(mrz.exp, 'exp');
          if (exp) add(exp.getTime() < Date.now() ? BAD : 'ok', exp.getTime() < Date.now() ? 'ID card has expired' : 'ID card is not expired', 'Expiry ' + exp.toISOString().slice(0, 10) + '.');
          const dob = mrzDate(mrz.dob, 'dob');
          if (dob) { const age = (Date.now() - dob.getTime()) / 31557600000; add(age < 18 ? BAD : 'ok', age < 18 ? 'Member is under 18' : 'Member is 18 or older', 'Age about ' + Math.floor(age) + '.'); }
          if (inp.idName) {
            const m = nameMatch(mrz.surname + ' ' + mrz.given, inp.idName);
            add(m >= 0.99 ? 'ok' : (m >= 0.5 || mrz.lowConf) ? 'warn' : BAD, 'Name on the ID matches the name typed', m >= 0.99 ? 'The names in the MRZ match what the member typed.' : 'MRZ shows "' + mrz.surname + ' ' + mrz.given + '". The member typed "' + inp.idName + '".');
          }
          if (inp.name) {
            const m2 = nameMatch(mrz.surname + ' ' + mrz.given, inp.name);
            if (m2 < 0.5) add('warn', 'Account name differs from the ID', 'The account name "' + inp.name + '" does not look like the name on the ID.');
          }
          if (inp.ninMask && mrz.nin) {
            const mk = String(inp.ninMask).toUpperCase().replace(/[^A-Z0-9]/g, ''), a = mrz.nin.slice(0, 2) + mrz.nin.slice(-3);
            add(mk === a ? 'ok' : BAD, 'ID number matches the number typed', mk === a ? 'The start and end of the number in the MRZ match what was typed.' : 'The ID number in the MRZ does not match the number the member typed.');
          }
        }
      } catch (e) { add('warn', 'Reading the back of the ID', 'Could not run: ' + e.message); }
    }

    // front text, cross-checked with the back
    if (imgs.front) {
      try {
        await loadTess(progress);
        say('Reading the front of the ID...');
        const fr = parseFront(await ocr(prep(imgs.front, 0, 1600), {}));
        if (!fr.nin && !fr.card && !fr.dates.length) add('warn', 'Front of the ID', 'Could not read the text on the front. Compare by eye.');
        else if (mrz) {
          const s = [];
          if (fr.nin && mrz.nin) s.push([fr.nin === mrz.nin, 'ID number']);
          if (fr.card && mrz.doc) s.push([fr.card === mrz.doc.replace(/</g, ''), 'card number']);
          const dobM = mrzDate(mrz.dob, 'dob');
          if (dobM && fr.dates.length) s.push([fr.dates.some(d => Math.abs(d.t - dobM.getTime()) < 86400000), 'date of birth']);
          if (mrz.surname.length > 2) s.push([fr.text.includes(mrz.surname) || toks(fr.text).some(t => t.length >= 5 && lev(t, mrz.surname) <= 1), 'surname']);
          if (!s.length) add('warn', 'Front matches back', 'Could not read enough on the front to compare.');
          else { const bad = s.filter(x => !x[0]).map(x => x[1]); add(!bad.length ? 'ok' : bad.length === s.length ? 'bad' : 'warn', 'Front matches back', !bad.length ? 'Compared ' + s.map(x => x[1]).join(', ') + ': all agree.' : 'These differ or could not be read: ' + bad.join(', ') + '. Check by eye.'); }
        }
      } catch (e) { add('warn', 'Reading the front of the ID', 'Could not run: ' + e.message); }
    }

    // faces
    if (imgs.front && imgs.selfie) {
      try {
        const f = await loadFace(progress);
        say('Finding faces...');
        const idF = await detect(f, imgs.front, 0.25), seF = await detect(f, imgs.selfie, 0.3);
        add(idF.length ? 'ok' : 'warn', 'Face on the ID front', idF.length ? 'Found.' : 'No clear face found on the ID photo. Retake the front in good light.');
        add(seF.length ? 'ok' : 'bad', 'Face in the selfie', seF.length ? 'Found.' : 'No face found in the selfie. It may be blurry, too dark or covered.');
        if (seF.length) add(seF.length >= 2 ? 'ok' : 'warn', 'ID card visible in the selfie', seF.length >= 2 ? 'A second, smaller face was found, which is the photo on the card held up.' : 'Only one face found. The card photo may not be readable. Check the card is held next to the face.');
        if (idF.length && seF.length) {
          say('Comparing the faces...');
          const dist = euclid(idF[0].d, seF[0].d);
          add(dist <= 0.5 ? 'ok' : dist <= 0.6 ? 'warn' : 'bad', 'Selfie face matches the ID photo',
            (dist <= 0.5 ? 'Looks like the same person' : dist <= 0.6 ? 'Borderline. ID photos are small and often old, so look closely yourself' : 'Does not look like the same person') + ' (distance ' + dist.toFixed(2) + ', lower is closer).');
        }
      } catch (e) { add('warn', 'Face checks', 'Could not run: ' + e.message); }
    }

    add('info', 'Liveness', 'A still photo cannot prove a live person. Look for a natural face, not a photo of a screen or a printout, and a card that is held in the hand.');
    const verdict = items.some(i => i.s === 'bad') ? 'problem' : items.some(i => i.s === 'warn') ? 'look' : 'ok';
    return { v: 1, at: new Date().toISOString(), verdict, items };
  }

  window.IDC = { quality, FLAG_TEXT, analyze, _t: { chkDigit, normaliseMRZ, parseTD1, mrzDate, nameMatch, parseFront, fixDigits } };
})();
