// === WEB AUDIO PROCEDURAL REGIONAL MUSIC ENGINE (mirrors MusicPlayer.gd) ===
// Zero-dependency Web Audio API lookahead step-sequencer for Terpene Cells: World Harvest.
// Exposes: MUSIC.play(trackName), MUSIC.stop(), MUSIC.setMuted(bool), MUSIC.muted

const MUSIC = {
  ctx: null,
  muted: false,
  volume: 0.26,
  currentTrack: '',

  _masterGain: null,
  _busFilter: null,
  _delayNode: null,
  _delayFeedback: null,
  _delayWet: null,
  _noiseBuffer: null,
  _drones: [],

  _timer: null,
  _step: 0,
  _nextStepTime: 0,
  _lookaheadMs: 25,
  _scheduleAheadSec: 0.12,
  _unlockBound: false,

  _midiToHz(midi) {
    return 440 * Math.pow(2, (midi - 69) / 12);
  },

  _ensureContext() {
    if (typeof window === 'undefined') return null;
    if (!this.ctx) {
      const AC = window.AudioContext || window.webkitAudioContext;
      if (!AC) return null;
      const ctx = new AC();
      this.ctx = ctx;

      // Master warm low-pass filter + output gain
      this._busFilter = ctx.createBiquadFilter();
      this._busFilter.type = 'lowpass';
      this._busFilter.frequency.value = 3800;
      this._busFilter.Q.value = 0.7;

      this._masterGain = ctx.createGain();
      this._masterGain.gain.value = this.muted ? 0.0001 : this.volume;

      this._busFilter.connect(this._masterGain);
      this._masterGain.connect(ctx.destination);

      // Warm tape-style dub/ambient delay bus
      this._delayNode = ctx.createDelay(1.0);
      this._delayNode.delayTime.value = 0.275;

      const delayFilter = ctx.createBiquadFilter();
      delayFilter.type = 'lowpass';
      delayFilter.frequency.value = 1750;

      this._delayFeedback = ctx.createGain();
      this._delayFeedback.gain.value = 0.34;

      this._delayWet = ctx.createGain();
      this._delayWet.gain.value = 0.24;

      this._delayNode.connect(delayFilter);
      delayFilter.connect(this._delayFeedback);
      this._delayFeedback.connect(this._delayNode);
      delayFilter.connect(this._delayWet);
      this._delayWet.connect(this._busFilter);

      // Shared white noise buffer for percussion
      const len = Math.floor(ctx.sampleRate * 0.5);
      const nb = ctx.createBuffer(1, len, ctx.sampleRate);
      const ch = nb.getChannelData(0);
      for (let i = 0; i < len; i++) {
        ch[i] = Math.random() * 2 - 1;
      }
      this._noiseBuffer = nb;
    }

    if (this.ctx.state === 'suspended') {
      this.ctx.resume().catch(() => {});
      this._bindUnlock();
    }
    return this.ctx;
  },

  _bindUnlock() {
    if (this._unlockBound || typeof window === 'undefined') return;
    this._unlockBound = true;
    const unlock = () => {
      if (this.ctx && this.ctx.state === 'suspended') {
        this.ctx.resume().catch(() => {});
      }
      window.removeEventListener('pointerdown', unlock);
      window.removeEventListener('keydown', unlock);
      this._unlockBound = false;
      if (!this.muted && this.currentTrack && !this._timer) {
        const track = this.currentTrack;
        this.currentTrack = '';
        this.play(track);
      }
    };
    window.addEventListener('pointerdown', unlock, { passive: true });
    window.addEventListener('keydown', unlock, { passive: true });
  },

  play(trackName) {
    if (!trackName) {
      this.stop();
      return;
    }
    const spec = this._tracks[trackName];
    if (!spec) return;
    if (trackName === this.currentTrack && this._timer !== null && !this.muted) {
      return;
    }

    this._stopSchedulerAndDrones();
    this.currentTrack = trackName;
    if (this.muted) return;

    const ctx = this._ensureContext();
    if (!ctx) return;

    const now = ctx.currentTime;
    this._busFilter.frequency.setTargetAtTime(spec.cutoff || 3800, now, 0.08);
    this._delayNode.delayTime.setTargetAtTime(spec.delayTime || 0.275, now, 0.05);
    this._delayFeedback.gain.setTargetAtTime(spec.delayFeedback != null ? spec.delayFeedback : 0.30, now, 0.05);
    this._delayWet.gain.setTargetAtTime(spec.delayWet != null ? spec.delayWet : 0.22, now, 0.05);
    this._masterGain.gain.setTargetAtTime(this.volume, now, 0.06);

    if (spec.droneFreqs && spec.droneFreqs.length > 0) {
      this._startDrones(spec.droneFreqs, spec.droneGain || 0.08);
    }

    this._step = 0;
    this._nextStepTime = now + 0.04;
    this._timer = setInterval(() => this._scheduler(), this._lookaheadMs);
  },

  stop() {
    this.currentTrack = '';
    this._stopSchedulerAndDrones();
  },

  setMuted(flag) {
    const nextMuted = Boolean(flag);
    this.muted = nextMuted;
    if (this.ctx && this._masterGain) {
      const now = this.ctx.currentTime;
      this._masterGain.gain.setTargetAtTime(nextMuted ? 0.0001 : this.volume, now, 0.04);
    }
    if (nextMuted) {
      this._stopSchedulerAndDrones();
    } else if (this.currentTrack) {
      const resumeTrack = this.currentTrack;
      this.currentTrack = '';
      this.play(resumeTrack);
    }
  },

  toggleMute() {
    this.setMuted(!this.muted);
    return this.muted;
  },

  _stopSchedulerAndDrones() {
    if (this._timer !== null) {
      clearInterval(this._timer);
      this._timer = null;
    }
    this._stopDrones();
  },

  _startDrones(freqs, gainLevel) {
    const ctx = this.ctx;
    if (!ctx) return;
    const now = ctx.currentTime;
    const droneBus = ctx.createGain();
    droneBus.gain.setValueAtTime(0.0001, now);
    droneBus.gain.linearRampToValueAtTime(gainLevel, now + 0.45);

    const filter = ctx.createBiquadFilter();
    filter.type = 'lowpass';
    filter.frequency.value = 950;
    filter.Q.value = 1.4;

    // Slow breathing tanpura shimmer LFO
    const lfo = ctx.createOscillator();
    const lfoGain = ctx.createGain();
    lfo.frequency.value = 0.42;
    lfoGain.gain.value = gainLevel * 0.22;
    lfo.connect(lfoGain);
    lfoGain.connect(droneBus.gain);
    lfo.start(now);

    droneBus.connect(filter);
    filter.connect(this._busFilter);

    const oscs = [lfo];
    for (let i = 0; i < freqs.length; i++) {
      const osc = ctx.createOscillator();
      osc.type = i === 0 ? 'sawtooth' : 'triangle';
      osc.frequency.value = freqs[i];
      const g = ctx.createGain();
      g.gain.value = (i === 0 ? 0.50 : 0.32) / freqs.length;
      osc.connect(g);
      g.connect(droneBus);
      osc.start(now);
      oscs.push(osc);
    }

    this._drones.push({ oscs, bus: droneBus, filter });
  },

  _stopDrones() {
    if (!this._drones.length) return;
    const ctx = this.ctx;
    const now = ctx ? ctx.currentTime : 0;
    for (let i = 0; i < this._drones.length; i++) {
      const d = this._drones[i];
      try {
        if (ctx) {
          d.bus.gain.cancelScheduledValues(now);
          d.bus.gain.setTargetAtTime(0.0001, now, 0.04);
        }
        for (let k = 0; k < d.oscs.length; k++) {
          d.oscs[k].stop(now + 0.18);
        }
      } catch (_e) {
        // Ignore already-stopped oscillator nodes
      }
    }
    this._drones = [];
  },

  _scheduler() {
    if (this.muted || !this.ctx || !this.currentTrack) return;
    if (this.ctx.state !== 'running') return;
    const spec = this._tracks[this.currentTrack];
    if (!spec) return;

    const now = this.ctx.currentTime;
    // Prevent catch-up note flood after backgrounded browser tab
    if (this._nextStepTime < now - 0.25) {
      this._nextStepTime = now + 0.04;
    }

    const stepDur = 60 / spec.bpm / 4; // 16th-note duration
    while (this._nextStepTime < now + this._scheduleAheadSec) {
      const swingOffset = (spec.swing && (this._step % 2 === 1)) ? stepDur * spec.swing : 0;
      spec.scheduleStep(this, this._step, this._nextStepTime + swingOffset, stepDur);
      this._nextStepTime += stepDur;
      this._step = (this._step + 1) % spec.steps;
    }
  },

  // ============================================================================
  // SYNTHESIS VOICES
  // ============================================================================

  _playPad(t, dur, midis, gain, cutoff) {
    const ctx = this.ctx;
    const perNote = gain / Math.max(1, midis.length);
    const filter = ctx.createBiquadFilter();
    filter.type = 'lowpass';
    filter.frequency.setValueAtTime(cutoff || 1400, t);
    filter.Q.value = 0.8;

    const env = ctx.createGain();
    env.gain.setValueAtTime(0.0001, t);
    env.gain.linearRampToValueAtTime(perNote, t + Math.min(0.45, dur * 0.35));
    env.gain.setValueAtTime(perNote * 0.85, t + dur * 0.7);
    env.gain.exponentialRampToValueAtTime(0.0001, t + dur + 0.12);

    filter.connect(env);
    env.connect(this._busFilter);

    for (let i = 0; i < midis.length; i++) {
      const freq = this._midiToHz(midis[i]);
      const o1 = ctx.createOscillator();
      const o2 = ctx.createOscillator();
      o1.type = 'triangle';
      o2.type = 'sine';
      o1.frequency.setValueAtTime(freq, t);
      o2.frequency.setValueAtTime(freq * 1.0035, t);
      o1.connect(filter);
      o2.connect(filter);
      o1.start(t);
      o2.start(t);
      o1.stop(t + dur + 0.15);
      o2.stop(t + dur + 0.15);
    }
  },

  _playHarp(t, dur, midi, gain, sendDelay) {
    const ctx = this.ctx;
    const freq = this._midiToHz(midi);
    const o1 = ctx.createOscillator();
    const o2 = ctx.createOscillator();
    o1.type = 'triangle';
    o2.type = 'sine';
    o1.frequency.setValueAtTime(freq, t);
    o2.frequency.setValueAtTime(freq * 2, t);

    const g2 = ctx.createGain();
    g2.gain.setValueAtTime(0.26, t);
    g2.gain.exponentialRampToValueAtTime(0.01, t + dur * 0.45);

    const env = ctx.createGain();
    env.gain.setValueAtTime(0.0001, t);
    env.gain.linearRampToValueAtTime(gain, t + 0.008);
    env.gain.exponentialRampToValueAtTime(0.0001, t + dur);

    o1.connect(env);
    o2.connect(g2);
    g2.connect(env);
    env.connect(this._busFilter);
    if (sendDelay) env.connect(this._delayNode);

    o1.start(t);
    o2.start(t);
    o1.stop(t + dur + 0.03);
    o2.stop(t + dur + 0.03);
  },

  _playSitar(t, dur, midi, gain, bendSemitones) {
    const ctx = this.ctx;
    const targetFreq = this._midiToHz(midi);
    const startFreq = targetFreq * Math.pow(2, (bendSemitones || 0) / 12);

    const osc = ctx.createOscillator();
    osc.type = 'sawtooth';
    osc.frequency.setValueAtTime(startFreq, t);
    osc.frequency.exponentialRampToValueAtTime(targetFreq, t + Math.min(0.11, dur * 0.35));

    // Resonant nasal bandpass gives sitar jawari buzz
    const bp = ctx.createBiquadFilter();
    bp.type = 'bandpass';
    bp.frequency.setValueAtTime(targetFreq * 2.4, t);
    bp.Q.value = 3.2;

    const env = ctx.createGain();
    env.gain.setValueAtTime(0.0001, t);
    env.gain.linearRampToValueAtTime(gain, t + 0.009);
    env.gain.exponentialRampToValueAtTime(0.0001, t + dur);

    osc.connect(bp);
    bp.connect(env);
    env.connect(this._busFilter);
    env.connect(this._delayNode);

    osc.start(t);
    osc.stop(t + dur + 0.04);
  },

  _playSubBass(t, dur, midi, gain) {
    const ctx = this.ctx;
    const freq = this._midiToHz(midi);
    const o1 = ctx.createOscillator();
    const o2 = ctx.createOscillator();
    o1.type = 'sine';
    o2.type = 'triangle';
    o1.frequency.setValueAtTime(freq, t);
    o2.frequency.setValueAtTime(freq, t);

    const g2 = ctx.createGain();
    g2.gain.value = 0.22;

    const lp = ctx.createBiquadFilter();
    lp.type = 'lowpass';
    lp.frequency.setValueAtTime(260, t);

    const env = ctx.createGain();
    env.gain.setValueAtTime(0.0001, t);
    env.gain.linearRampToValueAtTime(gain, t + 0.015);
    env.gain.setValueAtTime(gain * 0.85, t + dur * 0.72);
    env.gain.exponentialRampToValueAtTime(0.0001, t + dur);

    o1.connect(env);
    o2.connect(g2);
    g2.connect(lp);
    lp.connect(env);
    env.connect(this._busFilter);

    o1.start(t);
    o2.start(t);
    o1.stop(t + dur + 0.03);
    o2.stop(t + dur + 0.03);
  },

  _playSynthBass(t, dur, midi, gain, cutoffPeak, gritty) {
    const ctx = this.ctx;
    const freq = this._midiToHz(midi);
    const o1 = ctx.createOscillator();
    const o2 = ctx.createOscillator();
    o1.type = 'sawtooth';
    o2.type = gritty ? 'square' : 'sawtooth';
    o1.frequency.setValueAtTime(freq, t);
    o2.frequency.setValueAtTime(freq * (gritty ? 1.004 : 0.996), t);

    const lp = ctx.createBiquadFilter();
    lp.type = 'lowpass';
    lp.Q.value = gritty ? 3.0 : 2.0;
    lp.frequency.setValueAtTime(cutoffPeak || 1200, t);
    lp.frequency.exponentialRampToValueAtTime(gritty ? 280 : 180, t + dur);

    const env = ctx.createGain();
    env.gain.setValueAtTime(0.0001, t);
    env.gain.linearRampToValueAtTime(gain, t + 0.006);
    env.gain.exponentialRampToValueAtTime(0.0001, t + dur);

    o1.connect(lp);
    o2.connect(lp);
    lp.connect(env);
    env.connect(this._busFilter);

    o1.start(t);
    o2.start(t);
    o1.stop(t + dur + 0.02);
    o2.stop(t + dur + 0.02);
  },

  _playOrganSkank(t, dur, midis, gain) {
    const ctx = this.ctx;
    const perNote = gain / Math.max(1, midis.length);
    const bp = ctx.createBiquadFilter();
    bp.type = 'bandpass';
    bp.frequency.setValueAtTime(1150, t);
    bp.Q.value = 1.1;

    const env = ctx.createGain();
    env.gain.setValueAtTime(0.0001, t);
    env.gain.linearRampToValueAtTime(perNote, t + 0.006);
    env.gain.exponentialRampToValueAtTime(0.0001, t + dur);

    bp.connect(env);
    env.connect(this._busFilter);
    env.connect(this._delayNode);

    for (let i = 0; i < midis.length; i++) {
      const freq = this._midiToHz(midis[i]);
      const o1 = ctx.createOscillator();
      const o2 = ctx.createOscillator();
      o1.type = 'triangle';
      o2.type = 'sine';
      o1.frequency.setValueAtTime(freq, t);
      o2.frequency.setValueAtTime(freq * 2, t);
      o1.connect(bp);
      o2.connect(bp);
      o1.start(t);
      o2.start(t);
      o1.stop(t + dur + 0.02);
      o2.stop(t + dur + 0.02);
    }
  },

  _playGlassArp(t, dur, midi, gain) {
    const ctx = this.ctx;
    const freq = this._midiToHz(midi);
    const carrier = ctx.createOscillator();
    const mod = ctx.createOscillator();
    const modGain = ctx.createGain();

    carrier.type = 'sine';
    mod.type = 'sine';
    carrier.frequency.setValueAtTime(freq, t);
    mod.frequency.setValueAtTime(freq * 2.0, t);
    modGain.gain.setValueAtTime(freq * 1.15, t);
    modGain.gain.exponentialRampToValueAtTime(1.0, t + dur * 0.75);

    const env = ctx.createGain();
    env.gain.setValueAtTime(0.0001, t);
    env.gain.linearRampToValueAtTime(gain, t + 0.005);
    env.gain.exponentialRampToValueAtTime(0.0001, t + dur);

    mod.connect(modGain);
    modGain.connect(carrier.frequency);
    carrier.connect(env);
    env.connect(this._busFilter);
    env.connect(this._delayNode);

    carrier.start(t);
    mod.start(t);
    carrier.stop(t + dur + 0.02);
    mod.stop(t + dur + 0.02);
  },

  _playChime(t, dur, midi, gain) {
    const ctx = this.ctx;
    const freq = this._midiToHz(midi);
    const o1 = ctx.createOscillator();
    const o2 = ctx.createOscillator();
    o1.type = 'sine';
    o2.type = 'sine';
    o1.frequency.setValueAtTime(freq, t);
    o2.frequency.setValueAtTime(freq * 2.756, t);

    const g2 = ctx.createGain();
    g2.gain.setValueAtTime(0.32, t);
    g2.gain.exponentialRampToValueAtTime(0.001, t + dur * 0.55);

    const env = ctx.createGain();
    env.gain.setValueAtTime(0.0001, t);
    env.gain.linearRampToValueAtTime(gain, t + 0.007);
    env.gain.exponentialRampToValueAtTime(0.0001, t + dur);

    o1.connect(env);
    o2.connect(g2);
    g2.connect(env);
    env.connect(this._busFilter);
    env.connect(this._delayNode);

    o1.start(t);
    o2.start(t);
    o1.stop(t + dur + 0.03);
    o2.stop(t + dur + 0.03);
  },

  _playEPianoChord(t, dur, midis, gain) {
    const ctx = this.ctx;
    const perNote = gain / Math.max(1, midis.length);
    const lp = ctx.createBiquadFilter();
    lp.type = 'lowpass';
    lp.frequency.setValueAtTime(2200, t);
    lp.frequency.exponentialRampToValueAtTime(750, t + dur);

    const env = ctx.createGain();
    env.gain.setValueAtTime(0.0001, t);
    env.gain.linearRampToValueAtTime(perNote, t + 0.015);
    env.gain.exponentialRampToValueAtTime(0.0001, t + dur);

    lp.connect(env);
    env.connect(this._busFilter);

    for (let i = 0; i < midis.length; i++) {
      const freq = this._midiToHz(midis[i]);
      const o1 = ctx.createOscillator();
      const tine = ctx.createOscillator();
      const tineGain = ctx.createGain();
      o1.type = 'sine';
      tine.type = 'triangle';
      // Subtle lo-fi detune drift per voice
      o1.frequency.setValueAtTime(freq * (1 + (i - 2) * 0.0011), t);
      tine.frequency.setValueAtTime(freq * 3.0, t);
      tineGain.gain.setValueAtTime(0.18, t);
      tineGain.gain.exponentialRampToValueAtTime(0.001, t + 0.14);

      o1.connect(lp);
      tine.connect(tineGain);
      tineGain.connect(lp);
      o1.start(t);
      tine.start(t);
      o1.stop(t + dur + 0.03);
      tine.stop(t + 0.16);
    }
  },

  _playBossLead(t, dur, midi, gain) {
    const ctx = this.ctx;
    const freq = this._midiToHz(midi);
    const o1 = ctx.createOscillator();
    const o2 = ctx.createOscillator();
    o1.type = 'sawtooth';
    o2.type = 'square';
    o1.frequency.setValueAtTime(freq, t);
    o2.frequency.setValueAtTime(freq * 1.006, t);

    const bp = ctx.createBiquadFilter();
    bp.type = 'lowpass';
    bp.frequency.setValueAtTime(3600, t);
    bp.frequency.exponentialRampToValueAtTime(1400, t + dur);
    bp.Q.value = 2.2;

    const env = ctx.createGain();
    env.gain.setValueAtTime(0.0001, t);
    env.gain.linearRampToValueAtTime(gain, t + 0.006);
    env.gain.setValueAtTime(gain * 0.78, t + dur * 0.7);
    env.gain.exponentialRampToValueAtTime(0.0001, t + dur);

    o1.connect(bp);
    o2.connect(bp);
    bp.connect(env);
    env.connect(this._busFilter);
    env.connect(this._delayNode);

    o1.start(t);
    o2.start(t);
    o1.stop(t + dur + 0.02);
    o2.stop(t + dur + 0.02);
  },

  _playKick(t, gain, punchHz) {
    const ctx = this.ctx;
    const osc = ctx.createOscillator();
    const env = ctx.createGain();
    osc.type = 'sine';
    osc.frequency.setValueAtTime(punchHz || 145, t);
    osc.frequency.exponentialRampToValueAtTime(42, t + 0.12);

    env.gain.setValueAtTime(gain, t);
    env.gain.exponentialRampToValueAtTime(0.0001, t + 0.18);

    osc.connect(env);
    env.connect(this._busFilter);
    osc.start(t);
    osc.stop(t + 0.20);
  },

  _playSnare(t, gain, bright) {
    const ctx = this.ctx;
    // Snare body
    const body = ctx.createOscillator();
    const bodyEnv = ctx.createGain();
    body.type = 'triangle';
    body.frequency.setValueAtTime(210, t);
    body.frequency.exponentialRampToValueAtTime(115, t + 0.08);
    bodyEnv.gain.setValueAtTime(gain * 0.48, t);
    bodyEnv.gain.exponentialRampToValueAtTime(0.0001, t + 0.11);
    body.connect(bodyEnv);
    bodyEnv.connect(this._busFilter);
    body.start(t);
    body.stop(t + 0.12);

    // Filtered noise wires
    if (!this._noiseBuffer) return;
    const src = ctx.createBufferSource();
    src.buffer = this._noiseBuffer;
    const filt = ctx.createBiquadFilter();
    filt.type = bright ? 'highpass' : 'bandpass';
    filt.frequency.value = bright ? 1600 : 950;
    const nEnv = ctx.createGain();
    nEnv.gain.setValueAtTime(gain * (bright ? 0.80 : 0.50), t);
    nEnv.gain.exponentialRampToValueAtTime(0.0001, t + (bright ? 0.15 : 0.11));

    src.connect(filt);
    filt.connect(nEnv);
    nEnv.connect(this._busFilter);
    src.start(t);
    src.stop(t + 0.16);
  },

  _playHiHat(t, dur, gain) {
    const ctx = this.ctx;
    if (!this._noiseBuffer) return;
    const src = ctx.createBufferSource();
    src.buffer = this._noiseBuffer;
    const hp = ctx.createBiquadFilter();
    hp.type = 'highpass';
    hp.frequency.value = 6200;

    const env = ctx.createGain();
    env.gain.setValueAtTime(gain, t);
    env.gain.exponentialRampToValueAtTime(0.0001, t + dur);

    src.connect(hp);
    hp.connect(env);
    env.connect(this._busFilter);
    src.start(t);
    src.stop(t + dur + 0.01);
  },

  _playTabla(t, startHz, endHz, dur, gain) {
    const ctx = this.ctx;
    const osc = ctx.createOscillator();
    osc.type = 'sine';
    osc.frequency.setValueAtTime(startHz, t);
    osc.frequency.exponentialRampToValueAtTime(Math.max(30, endHz), t + dur * 0.65);

    const overtone = ctx.createOscillator();
    overtone.type = 'triangle';
    overtone.frequency.setValueAtTime(startHz * 1.52, t);
    overtone.frequency.exponentialRampToValueAtTime(Math.max(40, endHz * 1.52), t + dur * 0.65);

    const og = ctx.createGain();
    og.gain.value = 0.25;

    const env = ctx.createGain();
    env.gain.setValueAtTime(0.0001, t);
    env.gain.linearRampToValueAtTime(gain, t + 0.005);
    env.gain.exponentialRampToValueAtTime(0.0001, t + dur);

    osc.connect(env);
    overtone.connect(og);
    og.connect(env);
    env.connect(this._busFilter);

    osc.start(t);
    overtone.start(t);
    osc.stop(t + dur + 0.02);
    overtone.stop(t + dur + 0.02);
  },

  // ============================================================================
  // 7 REGIONAL THEMES
  // ============================================================================

  _tracks: {
    // 1. Title — Warm atmospheric sunset harp/pad arpeggio (D minor / A major)
    title: {
      bpm: 108,
      steps: 64,
      cutoff: 3600,
      delayTime: 0.41,
      delayFeedback: 0.34,
      delayWet: 0.26,
      scheduleStep(m, step, t, stepDur) {
        const bar = Math.floor(step / 16);
        const beatStep = step % 16;
        const chords = [
          [50, 53, 57, 64], // Dm9
          [46, 50, 53, 57], // Bbmaj7
          [43, 46, 50, 53], // Gm7
          [45, 49, 52, 55], // A7
        ];
        const roots = [38, 34, 31, 33];
        const arps = [
          [62, 65, 69, 72, 74, 69, 65, 64],
          [58, 62, 65, 69, 70, 65, 62, 65],
          [55, 58, 62, 65, 67, 62, 58, 62],
          [57, 61, 64, 69, 73, 69, 64, 61],
        ];
        if (beatStep === 0) {
          m._playPad(t, stepDur * 16.5, chords[bar], 0.30, 1500);
          m._playSubBass(t, stepDur * 15, roots[bar], 0.26);
        }
        if (beatStep % 2 === 0) {
          const note = arps[bar][beatStep / 2];
          m._playHarp(t, stepDur * 5.5, note, 0.22, true);
        }
      },
    },

    // 2. Hindu Kush — Mystic Phrygian sitar-plucked drone + tabla percussive pulse
    hindu_kush: {
      bpm: 108,
      steps: 64,
      cutoff: 3900,
      delayTime: 0.416,
      delayFeedback: 0.32,
      delayWet: 0.24,
      droneFreqs: [73.42, 110.0, 146.83],
      droneGain: 0.16,
      scheduleStep(m, step, t, stepDur) {
        const sitarMap = {
          0: [62, 6, -1],
          6: [63, 4, 0],
          10: [65, 4, -1],
          14: [63, 2, 0],
          16: [62, 6, 1],
          22: [60, 4, 0],
          26: [62, 6, -2],
          32: [69, 6, -1],
          38: [70, 4, 0],
          42: [69, 4, 1],
          46: [67, 4, 0],
          50: [65, 4, 1],
          54: [63, 4, 0],
          58: [62, 6, 1],
        };
        const ev = sitarMap[step];
        if (ev) {
          m._playSitar(t, stepDur * ev[1] * 1.4, ev[0], 0.26, ev[2]);
        }

        const local = step % 16;
        if (local === 0 || local === 6 || local === 8 || local === 12) {
          m._playTabla(t, 134, 74, 0.22, local === 0 ? 0.34 : 0.23);
        }
        if (local === 2 || local === 4 || local === 10 || local === 14 || local === 15) {
          const hi = (local === 4 || local === 14) ? 340 : 455;
          m._playTabla(t, hi, hi * 0.94, 0.095, 0.18);
        }
      },
    },

    // 3. Kingston Docks — Warm dub reggae sub-bass + off-beat organ skank + crisp hi-hat
    kingston_docks: {
      bpm: 82,
      steps: 32,
      swing: 0.14,
      cutoff: 2900,
      delayTime: 0.548, // dotted 8th dub tape echo at 82 BPM
      delayFeedback: 0.44,
      delayWet: 0.34,
      scheduleStep(m, step, t, stepDur) {
        const bassMap = {
          0: [31, 5],
          6: [31, 2],
          8: [34, 4],
          12: [38, 3],
          16: [36, 5],
          22: [36, 2],
          24: [34, 4],
          28: [33, 2],
          30: [31, 2],
        };
        const b = bassMap[step];
        if (b) {
          m._playSubBass(t, stepDur * b[1] * 0.95, b[0], 0.44);
        }

        // Off-beat organ skank on every "&" (steps 2, 6, 10, 14, 18, 22, 26, 30)
        if (step % 4 === 2) {
          let chord = [55, 58, 62, 67]; // Gm
          if (step >= 16 && step < 24) chord = [55, 60, 63, 67]; // Cm
          else if (step >= 24) chord = [57, 60, 62, 66]; // D7
          m._playOrganSkank(t, 0.13, chord, 0.30);
        }

        const local = step % 16;
        if (local === 0) m._playKick(t, 0.22, 115);
        if (local === 8) {
          // Classic one-drop heavy kick + snare rim on beat 3
          m._playKick(t, 0.44, 132);
          m._playSnare(t, 0.24, false);
        }
        const openHat = local === 10 || local === 14;
        m._playHiHat(t, openHat ? 0.085 : 0.035, local % 2 === 0 ? 0.13 : 0.07);
      },
    },

    // 4. Amsterdam Canals — Moody dark Dutch synthwave bass pulse + glassy arpeggio
    amsterdam_canals: {
      bpm: 112,
      steps: 64,
      cutoff: 4800,
      delayTime: 0.401,
      delayFeedback: 0.34,
      delayWet: 0.26,
      scheduleStep(m, step, t, stepDur) {
        const bar = Math.floor(step / 16);
        const local = step % 16;
        const roots = [36, 32, 29, 31]; // Cm -> Ab -> Fm -> G
        const pads = [
          [48, 51, 55, 60],
          [44, 48, 51, 56],
          [41, 44, 48, 53],
          [43, 47, 50, 55],
        ];
        const arps = [
          [60, 63, 67, 70, 72, 70, 67, 63],
          [56, 60, 63, 67, 68, 67, 63, 60],
          [53, 56, 60, 63, 65, 63, 60, 56],
          [55, 59, 62, 65, 67, 65, 62, 59],
        ];

        if (local === 0) {
          m._playPad(t, stepDur * 16.2, pads[bar], 0.22, 1300);
        }
        if (local % 2 === 0) {
          const eighth = local / 2;
          const oct = (eighth === 3 || eighth === 7) ? 12 : 0;
          m._playSynthBass(t, stepDur * 1.75, roots[bar] + oct, 0.28, 1150, false);
        }
        const arpNote = arps[bar][local % 8];
        m._playGlassArp(t, stepDur * 1.55, arpNote, 0.14);

        if (local === 0 || local === 8) m._playKick(t, 0.36, 145);
        if (local === 4 || local === 12) m._playSnare(t, 0.24, true);
        if (local % 2 === 1) m._playHiHat(t, 0.04, 0.085);
      },
    },

    // 5. Emerald Triangle — Lush ancient redwood low synth pads + rhythmic mystical chimes
    emerald_triangle: {
      bpm: 100,
      steps: 64,
      cutoff: 3200,
      delayTime: 0.45,
      delayFeedback: 0.40,
      delayWet: 0.32,
      scheduleStep(m, step, t, stepDur) {
        const bar = Math.floor(step / 16);
        const local = step % 16;
        const chords = [
          [40, 47, 50, 54, 55], // Em9
          [45, 52, 55, 57, 61], // A13
          [36, 43, 47, 52, 55], // Cmaj7
          [35, 42, 45, 50, 54], // Bm7
        ];
        if (local === 0) {
          m._playPad(t, stepDur * 17.0, chords[bar], 0.34, 1150);
          m._playSubBass(t, stepDur * 7.0, chords[bar][0], 0.22);
          m._playTabla(t, 88, 52, 0.24, 0.17);
        }
        if (local === 10) {
          m._playTabla(t, 96, 58, 0.20, 0.12);
        }

        const chimeMap = {
          0: 76, 3: 79, 6: 83, 10: 78, 13: 81,
          16: 76, 19: 81, 22: 85, 26: 79, 30: 76,
          32: 79, 35: 83, 38: 86, 42: 83, 45: 79,
          48: 78, 51: 81, 54: 83, 58: 78, 61: 74,
        };
        if (chimeMap[step] !== undefined) {
          m._playChime(t, 1.35, chimeMap[step], 0.15);
        }
      },
    },

    // 6. Greenhouse — Serene warm lo-fi botanical chords
    greenhouse: {
      bpm: 80,
      steps: 32,
      swing: 0.12,
      cutoff: 2400,
      delayTime: 0.375,
      delayFeedback: 0.25,
      delayWet: 0.18,
      scheduleStep(m, step, t, stepDur) {
        const chordIdx = Math.floor(step / 8);
        const chordLocal = step % 8;
        const chords = [
          [53, 57, 60, 64, 67], // Fmaj9
          [52, 55, 59, 62, 67], // Em7
          [50, 53, 57, 60, 64], // Dm9
          [48, 52, 55, 59, 62], // Cmaj9
        ];
        const roots = [41, 40, 38, 36];
        if (chordLocal === 0) {
          m._playEPianoChord(t, stepDur * 8.4, chords[chordIdx], 0.34);
          m._playSubBass(t, stepDur * 7.2, roots[chordIdx], 0.22);
        }

        const droplets = { 2: 72, 5: 76, 10: 74, 13: 71, 18: 69, 21: 72, 26: 76, 29: 74 };
        if (droplets[step] !== undefined) {
          m._playHarp(t, 0.85, droplets[step], 0.13, true);
        }

        const barLocal = step % 16;
        if (barLocal === 0) m._playKick(t, 0.22, 104);
        if (barLocal === 10) m._playKick(t, 0.17, 98);
        if (barLocal === 4 || barLocal === 12) m._playSnare(t, 0.11, false);
        if (barLocal % 2 === 0) m._playHiHat(t, 0.032, 0.055);
      },
    },

    // 7. Boss — Driving Dead Cells-style dark rock/synth boss theme
    boss: {
      bpm: 144,
      steps: 64,
      cutoff: 6200,
      delayTime: 0.3125,
      delayFeedback: 0.24,
      delayWet: 0.16,
      scheduleStep(m, step, t, stepDur) {
        const bar = Math.floor(step / 16);
        const local = step % 16;
        const roots = [28, 36, 38, 35]; // Em -> C -> D -> B7/F
        const bassPattern = [0, 0, 12, 0, 7, 0, 10, 0, 0, 0, 12, 0, 7, 5, 3, 2];

        let offSemi = bassPattern[local];
        if (bar === 3 && local >= 12) {
          offSemi = (local === 12 || local === 13) ? 1 : 0;
        }
        m._playSynthBass(
          t,
          stepDur * 0.90,
          roots[bar] + offSemi,
          local % 4 === 0 ? 0.30 : 0.22,
          1900,
          true
        );

        const leadMap = {
          0: [64, 3], 3: [67, 3], 6: [71, 2], 8: [72, 4], 12: [71, 2], 14: [67, 2],
          16: [69, 3], 19: [72, 3], 22: [76, 2], 24: [74, 4], 28: [72, 4],
          32: [74, 3], 35: [71, 3], 38: [69, 2], 40: [67, 4], 44: [66, 4],
          48: [63, 3], 51: [66, 3], 54: [71, 2], 56: [75, 4], 60: [71, 2], 62: [66, 2],
        };
        const ld = leadMap[step];
        if (ld) {
          m._playBossLead(t, stepDur * ld[1] * 0.95, ld[0], 0.20);
        }

        if (local === 0 || local === 3 || local === 6 || local === 8 || local === 10 || local === 14) {
          m._playKick(t, 0.42, 165);
        }
        if (local === 4 || local === 12 || (bar === 3 && (local === 14 || local === 15))) {
          m._playSnare(t, 0.32, true);
        }
        if (local % 2 === 0) {
          m._playHiHat(t, 0.035, 0.11);
        }
      },
    },
  },
};
