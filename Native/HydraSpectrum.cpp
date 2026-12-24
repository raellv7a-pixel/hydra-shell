#include "HydraSpectrum.h"

#include <pipewire/context.h>
#include <pipewire/core.h>
#include <pipewire/keys.h>
#include <pipewire/pipewire.h>
#include <pipewire/properties.h>
#include <pipewire/stream.h>
#include <pipewire/thread-loop.h>
#include <spa/param/audio/raw-utils.h>
#include <spa/pod/builder.h>

#include <algorithm>
#include <array>
#include <atomic>
#include <cmath>
#include <chrono>
#include <cstdint>
#include <cstring>
#include <mutex>

namespace {

constexpr int kFftSize = 2048;
constexpr int kRingSize = 8192;
constexpr uint64_t kRingMask = kRingSize - 1;
constexpr int kMaxBands = 128;
constexpr uint32_t kSampleRate = 48000;
constexpr float kSilencePeak = 1e-4f;
constexpr float kIdleFloor = 0.004f;
constexpr double kMinDb = -60.0;
constexpr double kPi = 3.14159265358979323846;

void ensurePipewireInit() {
  static std::once_flag once;
  std::call_once(once, [] { pw_init(nullptr, nullptr); });
}

} // namespace

// Audio capture and FFT live behind a small engine so the QML object header
// stays free of PipeWire and SPA types. The stream negotiates native mono F32
// at 48 kHz; the RT callback only copies samples into a fixed ring buffer and
// all DSP/QML work runs on the Qt thread.
class SpectrumEngine {
public:
  SpectrumEngine() = default;
  ~SpectrumEngine();

  bool start(const QString &target, bool sink);
  void stop();
  void resetSmoothing();
  bool running() const { return m_stream != nullptr; }

  // Returns true when a new set of band values should be published.
  bool tick(int bands, double lowerCutoff, double upperCutoff,
            double noiseReduction, bool smoothing, QVector<float> &out,
            bool &idleOut);

private:
  struct Dsp;

  static void onProcess(void *data);

  void consume(const char *data, uint32_t size, uint32_t stride);
  void prepareFft();
  void fft();
  void ensureLayout(int bands, double lower, double upper);

  // PipeWire objects (owned by the dedicated thread loop).
  pw_thread_loop *m_loop = nullptr;
  pw_context *m_context = nullptr;
  pw_core *m_core = nullptr;
  pw_stream *m_stream = nullptr;
  spa_hook m_hook = {};

  // Shared with the PipeWire thread. Single producer / single consumer ring
  // with release/acquire publication.
  std::array<std::atomic<float>, kRingSize> m_ring;
  std::atomic<uint64_t> m_write{0};

  // Main-thread DSP state.
  uint64_t m_lastWrite = 0;
  std::chrono::steady_clock::time_point m_lastSamples{};
  bool m_idle = true;
  std::array<float, kMaxBands> m_smoothed{};
  std::array<int, kMaxBands> m_bandLo{};
  std::array<int, kMaxBands> m_bandHi{};
  bool m_layoutValid = false;
  int m_layoutBands = 0;
  double m_layoutLower = 0.0;
  double m_layoutUpper = 0.0;
  std::unique_ptr<Dsp> m_dsp;
};

struct SpectrumEngine::Dsp {
  std::array<float, kFftSize> window{};
  std::array<float, kFftSize> re{};
  std::array<float, kFftSize> im{};
  std::array<uint16_t, kFftSize> bitrev{};
  std::array<float, kFftSize / 2> twCos{};
  std::array<float, kFftSize / 2> twSin{};
  float sumWindow = 0.0f;
};

SpectrumEngine::~SpectrumEngine() { stop(); }

void SpectrumEngine::prepareFft() {
  m_dsp = std::make_unique<Dsp>();
  Dsp &dsp = *m_dsp;

  int bits = 0;
  for (int n = kFftSize; n > 1; n >>= 1)
    ++bits;
  for (int i = 0; i < kFftSize; ++i) {
    uint16_t value = static_cast<uint16_t>(i);
    uint16_t reversed = 0;
    for (int b = 0; b < bits; ++b) {
      reversed = static_cast<uint16_t>((reversed << 1) | (value & 1));
      value >>= 1;
    }
    dsp.bitrev[i] = reversed;
  }

  for (int k = 0; k < kFftSize / 2; ++k) {
    const double angle = -2.0 * kPi * k / kFftSize;
    dsp.twCos[k] = static_cast<float>(std::cos(angle));
    dsp.twSin[k] = static_cast<float>(std::sin(angle));
  }

  double sum = 0.0;
  for (int i = 0; i < kFftSize; ++i) {
    const float w = static_cast<float>(
        0.5 - 0.5 * std::cos(2.0 * kPi * i / (kFftSize - 1)));
    dsp.window[i] = w;
    sum += w;
  }
  dsp.sumWindow = static_cast<float>(sum);
}

void SpectrumEngine::fft() {
  Dsp &dsp = *m_dsp;
  for (int i = 0; i < kFftSize; ++i) {
    const int j = dsp.bitrev[i];
    if (j > i) {
      std::swap(dsp.re[i], dsp.re[j]);
      std::swap(dsp.im[i], dsp.im[j]);
    }
  }

  for (int len = 2; len <= kFftSize; len <<= 1) {
    const int half = len >> 1;
    const int step = kFftSize / len;
    for (int i = 0; i < kFftSize; i += len) {
      for (int k = 0; k < half; ++k) {
        const int tw = k * step;
        const float wr = dsp.twCos[tw];
        const float wi = dsp.twSin[tw];
        const int a = i + k;
        const int b = a + half;
        const float xr = dsp.re[b] * wr - dsp.im[b] * wi;
        const float xi = dsp.re[b] * wi + dsp.im[b] * wr;
        dsp.re[b] = dsp.re[a] - xr;
        dsp.im[b] = dsp.im[a] - xi;
        dsp.re[a] += xr;
        dsp.im[a] += xi;
      }
    }
  }
}

bool SpectrumEngine::start(const QString &target, bool sink) {
  if (target.isEmpty())
    return false;
  stop();
  ensurePipewireInit();
  resetSmoothing();
  m_write.store(0, std::memory_order_relaxed);
  m_lastWrite = 0;

  m_loop = pw_thread_loop_new("hydra-spectrum", nullptr);
  if (!m_loop)
    return false;
  m_context = pw_context_new(pw_thread_loop_get_loop(m_loop), nullptr, 0);
  if (!m_context) {
    pw_thread_loop_destroy(m_loop);
    m_loop = nullptr;
    return false;
  }
  if (pw_thread_loop_start(m_loop) < 0) {
    stop();
    return false;
  }

  uint8_t podBuffer[1024];
  struct spa_pod_builder builder = SPA_POD_BUILDER_INIT(podBuffer, sizeof(podBuffer));
  struct spa_audio_info_raw raw = {};
  raw.format = SPA_AUDIO_FORMAT_F32;
  raw.rate = kSampleRate;
  raw.channels = 1;
  raw.position[0] = SPA_AUDIO_CHANNEL_MONO;
  const struct spa_pod *params[1];
  params[0] = spa_format_audio_raw_build(&builder, SPA_PARAM_EnumFormat, &raw);
  if (!params[0]) {
    stop();
    return false;
  }

  static const struct pw_stream_events events = []() {
    struct pw_stream_events e = {};
    e.version = PW_VERSION_STREAM_EVENTS;
    e.process = &SpectrumEngine::onProcess;
    return e;
  }();

  pw_thread_loop_lock(m_loop);
  m_core = pw_context_connect(m_context, nullptr, 0);
  if (m_core) {
    struct pw_properties *props = pw_properties_new(
        PW_KEY_MEDIA_TYPE, "Audio",
        PW_KEY_MEDIA_CATEGORY, "Monitor",
        PW_KEY_MEDIA_ROLE, "Music",
        PW_KEY_NODE_NAME, "hydra-spectrum-capture",
        PW_KEY_STREAM_IS_LIVE, "true",
        PW_KEY_TARGET_OBJECT, target.toUtf8().constData(),
        "node.dont-fallback", "true",
        nullptr);
    if (props) {
      pw_properties_set(props, PW_KEY_NODE_DONT_RECONNECT, "true");
      pw_properties_set(props, PW_KEY_STREAM_MONITOR, "true");
      pw_properties_set(props, PW_KEY_NODE_PASSIVE, "true");
      // Monitor sink output only. A sink link never keeps a microphone or
      // hardware device active.
      if (sink)
        pw_properties_set(props, PW_KEY_STREAM_CAPTURE_SINK, "true");
      m_stream = pw_stream_new(m_core, "hydra-spectrum", props);
      if (m_stream) {
        spa_zero(m_hook);
        pw_stream_add_listener(m_stream, &m_hook, &events, this);
        const auto flags = static_cast<enum pw_stream_flags>(
            PW_STREAM_FLAG_AUTOCONNECT | PW_STREAM_FLAG_MAP_BUFFERS |
            PW_STREAM_FLAG_RT_PROCESS);
        if (pw_stream_connect(m_stream, PW_DIRECTION_INPUT, PW_ID_ANY, flags,
                              params, 1) < 0) {
          pw_stream_destroy(m_stream);
          m_stream = nullptr;
        }
      }
    }
  }
  pw_thread_loop_unlock(m_loop);

  if (!m_stream) {
    stop();
    return false;
  }
  return true;
}

void SpectrumEngine::stop() {
  if (!m_loop && !m_context && !m_core && !m_stream) {
    m_write.store(0, std::memory_order_relaxed);
    m_lastWrite = 0;
    return;
  }
  if (m_loop) {
    pw_thread_loop_lock(m_loop);
    if (m_stream) {
      pw_stream_disconnect(m_stream);
      pw_stream_destroy(m_stream);
      m_stream = nullptr;
    }
    if (m_core) {
      pw_core_disconnect(m_core);
      m_core = nullptr;
    }
    pw_thread_loop_unlock(m_loop);
    pw_thread_loop_stop(m_loop);
  }
  if (m_context) {
    pw_context_destroy(m_context);
    m_context = nullptr;
  }
  if (m_loop) {
    pw_thread_loop_destroy(m_loop);
    m_loop = nullptr;
  }
  resetSmoothing();
  m_write.store(0, std::memory_order_relaxed);
  m_lastWrite = 0;
}

void SpectrumEngine::resetSmoothing() {
  std::fill(m_smoothed.begin(), m_smoothed.end(), 0.0f);
  m_idle = true;
  m_layoutValid = false;
}

void SpectrumEngine::consume(const char *data, uint32_t size, uint32_t stride) {
  if (!data || stride < sizeof(float))
    return;
  uint32_t frames = size / stride;
  if (frames == 0)
    return;
  if (frames > kRingSize) {
    data += static_cast<size_t>(frames - kRingSize) * stride;
    frames = kRingSize;
  }
  uint64_t w = m_write.load(std::memory_order_relaxed);
  for (uint32_t f = 0; f < frames; ++f) {
    float sample = 0.0f;
    std::memcpy(&sample, data + static_cast<size_t>(f) * stride, sizeof(sample));
    if (!std::isfinite(sample))
      sample = 0.0f;
    m_ring[w & kRingMask].store(sample, std::memory_order_relaxed);
    ++w;
  }
  m_write.store(w, std::memory_order_release);
}

void SpectrumEngine::onProcess(void *data) {
  auto *self = static_cast<SpectrumEngine *>(data);
  if (!self || !self->m_stream)
    return;
  pw_stream *stream = self->m_stream;
  while (struct pw_buffer *buffer = pw_stream_dequeue_buffer(stream)) {
    struct spa_buffer *buf = buffer->buffer;
    if (buf && buf->n_datas > 0) {
      struct spa_data *d = &buf->datas[0];
      if (d->data) {
        const uint32_t maxSize = d->maxsize;
        const struct spa_chunk *chunk = d->chunk;
        uint32_t offset = chunk ? chunk->offset : 0;
        uint32_t size = chunk ? chunk->size : maxSize;
        if (offset > maxSize)
          offset = maxSize;
        if (size > maxSize - offset)
          size = maxSize - offset;
        const uint32_t stride =
            (chunk && chunk->stride >= sizeof(float)) ? chunk->stride
                                                      : sizeof(float);
        self->consume(static_cast<const char *>(d->data) + offset, size, stride);
      }
    }
    pw_stream_queue_buffer(stream, buffer);
  }
}

void SpectrumEngine::ensureLayout(int bands, double lower, double upper) {
  if (m_layoutValid && m_layoutBands == bands && m_layoutLower == lower &&
      m_layoutUpper == upper)
    return;
  const double nyquist = kSampleRate * 0.5;
  double lo = std::clamp(lower, 1.0, nyquist * 0.95);
  double hi = std::clamp(upper, lo * 1.01, nyquist);
  if (!(hi > lo)) {
    lo = 20.0;
    hi = nyquist;
  }
  const double ratio = hi / lo;
  for (int b = 0; b < bands; ++b) {
    const double f0 = lo * std::pow(ratio, static_cast<double>(b) / bands);
    const double f1 = lo * std::pow(ratio, static_cast<double>(b + 1) / bands);
    int k0 = static_cast<int>(std::floor(f0 * kFftSize / static_cast<double>(kSampleRate)));
    int k1 = static_cast<int>(std::ceil(f1 * kFftSize / static_cast<double>(kSampleRate)));
    k0 = std::clamp(k0, 1, kFftSize / 2 - 1);
    k1 = std::clamp(k1, k0 + 1, kFftSize / 2);
    m_bandLo[b] = k0;
    m_bandHi[b] = k1;
  }
  m_layoutValid = true;
  m_layoutBands = bands;
  m_layoutLower = lower;
  m_layoutUpper = upper;
}

bool SpectrumEngine::tick(int bands, double lowerCutoff, double upperCutoff,
                          double noiseReduction, bool smoothing,
                          QVector<float> &out, bool &idleOut) {
  const uint64_t w = m_write.load(std::memory_order_acquire);
  // A passive stream stops receiving buffers when playback pauses. Clear the
  // last frame once, without flickering between callbacks at high refresh rates.
  if (w == m_lastWrite) {
    if (!m_idle && std::chrono::steady_clock::now() - m_lastSamples >= std::chrono::milliseconds(200)) {
      resetSmoothing();
      out.fill(0.0f, bands);
      idleOut = true;
      return true;
    }
    idleOut = m_idle;
    return false;
  }
  m_lastWrite = w;
  m_lastSamples = std::chrono::steady_clock::now();

  bands = std::clamp(bands, 1, kMaxBands);
  bool anyBefore = false;
  for (int b = 0; b < bands; ++b) {
    if (m_smoothed[b] > 0.0f) {
      anyBefore = true;
      break;
    }
  }

  const int have = static_cast<int>(std::min<uint64_t>(w, kFftSize));
  const int pad = kFftSize - have;
  float peak = 0.0f;
  for (int i = 0; i < have; ++i) {
    const float s =
        m_ring[(w - have + static_cast<uint64_t>(i)) & kRingMask].load(
            std::memory_order_relaxed);
    peak = std::max(peak, std::fabs(s));
  }

  const float nr = static_cast<float>(std::clamp(noiseReduction, 0.0, 0.99));
  bool changed = false;

  if (peak >= kSilencePeak) {
    if (!m_dsp)
      prepareFft();
    Dsp &dsp = *m_dsp;
    std::fill(dsp.re.begin(), dsp.re.end(), 0.0f);
    std::fill(dsp.im.begin(), dsp.im.end(), 0.0f);
    for (int i = 0; i < have; ++i) {
      const float s =
          m_ring[(w - have + static_cast<uint64_t>(i)) & kRingMask].load(
              std::memory_order_relaxed);
      dsp.re[pad + i] = s * dsp.window[pad + i];
    }
    fft();

    ensureLayout(bands, lowerCutoff, upperCutoff);
    const double invSum = 2.0 / std::max(1.0, static_cast<double>(dsp.sumWindow));
    for (int b = 0; b < bands; ++b) {
      double sumSq = 0.0;
      for (int k = m_bandLo[b]; k < m_bandHi[b]; ++k) {
        const double re = dsp.re[k];
        const double im = dsp.im[k];
        sumSq += re * re + im * im;
      }
      const double amp = std::sqrt(sumSq) * invSum;
      const double db = 20.0 * std::log10(amp + 1e-9);
      const float target = static_cast<float>(
          std::clamp((db - kMinDb) / (-kMinDb), 0.0, 1.0));
      const float prev = m_smoothed[b];
      float next = target;
      if (smoothing && target < prev)
        next = std::max(target, prev * nr);
      m_smoothed[b] = std::clamp(next, 0.0f, 1.0f);
    }
    m_idle = false;
    changed = true;
  } else {
    // Silence: decay once per audio callback. Already-idle silence stays a
    // no-op so no values are allocated, emitted or decayed per frame.
    float maxValue = 0.0f;
    for (int b = 0; b < bands; ++b) {
      const float v = smoothing ? m_smoothed[b] * nr : 0.0f;
      m_smoothed[b] = v;
      maxValue = std::max(maxValue, v);
    }
    if (maxValue < kIdleFloor) {
      for (int b = 0; b < bands; ++b)
        m_smoothed[b] = 0.0f;
      changed = anyBefore || !m_idle;
      m_idle = true;
    } else {
      m_idle = false;
      changed = true;
    }
  }

  if (changed) {
    if (out.size() != bands)
      out.resize(bands);
    for (int b = 0; b < bands; ++b)
      out[b] = m_smoothed[b];
  }
  idleOut = m_idle;
  return changed;
}

HydraSpectrum::HydraSpectrum(QObject *parent)
    : QObject(parent), m_engine(std::make_unique<SpectrumEngine>()) {
  m_timer.setTimerType(Qt::PreciseTimer);
  m_timer.setInterval(std::max(1, static_cast<int>(std::lround(1000.0 / m_frameRate))));
  m_timer.setSingleShot(false);
  connect(&m_timer, &QTimer::timeout, this, &HydraSpectrum::tick);
  resetValues();
}

HydraSpectrum::~HydraSpectrum() {
  m_timer.stop();
  if (m_engine)
    m_engine->stop();
}

void HydraSpectrum::resetValues() {
  QVariantList values;
  values.reserve(m_bandCount);
  for (int i = 0; i < m_bandCount; ++i)
    values.append(0.0);
  m_values = std::move(values);
}

void HydraSpectrum::resetOutput() {
  if (m_engine)
    m_engine->resetSmoothing();
  resetValues();
  emit valuesChanged();
  if (!m_idle) {
    m_idle = true;
    emit idleChanged();
  }
}

void HydraSpectrum::refreshTarget() {
  m_hasTarget = false;
  m_target.clear();
  m_targetSink = false;
  if (!m_node)
    return;

  const QVariantMap properties = m_node->property("properties").toMap();

  // Never use the numeric id as a serial. Prefer the stable public
  // object.serial, otherwise the immutable public node.name.
  bool ok = false;
  const qulonglong serial = properties.value(QStringLiteral("object.serial"))
                                .toULongLong(&ok);
  if (ok && serial != 0) {
    m_target = QString::number(serial);
  } else {
    QString name = properties.value(QStringLiteral("node.name")).toString();
    if (name.isEmpty())
      name = m_node->property("name").toString();
    if (!name.isEmpty())
      m_target = name;
  }
  if (m_target.isEmpty())
    return;

  bool sink = m_node->property("isSink").toBool();
  const QString mediaClass =
      properties.value(QStringLiteral("media.class")).toString();
  if (mediaClass.contains(QStringLiteral("Sink"), Qt::CaseInsensitive))
    sink = true;
  m_hasTarget = true;
  m_targetSink = sink;
}

void HydraSpectrum::syncTimer() {
  const bool run = m_enabled && m_hasTarget && m_engine && m_engine->running();
  if (run && !m_timer.isActive())
    m_timer.start();
  else if (!run && m_timer.isActive())
    m_timer.stop();
}

void HydraSpectrum::setNode(QObject *node) {
  if (m_node == node)
    return;
  if (m_node)
    disconnect(m_node, nullptr, this, nullptr);
  m_node = node;
  if (m_node) {
    connect(m_node, &QObject::destroyed, this, [this]() {
      const bool wasRunning = m_engine && m_engine->running();
      m_node = nullptr;
      refreshTarget();
      if (wasRunning) {
        m_engine->stop();
        resetOutput();
      }
      syncTimer();
      emit nodeChanged();
    });
  }

  const QString oldTarget = m_target;
  const bool oldSink = m_targetSink;
  const bool oldHasTarget = m_hasTarget;
  refreshTarget();
  const bool targetChanged = oldHasTarget != m_hasTarget || oldTarget != m_target ||
                             oldSink != m_targetSink;

  if (m_engine && (targetChanged || !m_hasTarget)) {
    const bool wasRunning = m_engine->running();
    if (wasRunning)
      m_engine->stop();
    if (m_enabled && m_hasTarget) {
      resetOutput();
      m_engine->start(m_target, m_targetSink);
    } else if (wasRunning) {
      resetOutput();
    }
  } else if (m_enabled && m_hasTarget && m_engine && !m_engine->running()) {
    resetOutput();
    m_engine->start(m_target, m_targetSink);
  }

  syncTimer();
  emit nodeChanged();
}

void HydraSpectrum::setEnabled(bool enabled) {
  if (m_enabled == enabled)
    return;
  m_enabled = enabled;
  if (m_engine) {
    if (m_enabled && m_hasTarget) {
      resetOutput();
      if (!m_engine->running())
        m_engine->start(m_target, m_targetSink);
    } else if (m_engine->running()) {
      m_engine->stop();
      resetOutput();
    }
  }
  syncTimer();
  emit enabledChanged();
}

void HydraSpectrum::setBandCount(int count) {
  count = std::clamp(count, 8, kMaxBands);
  if (m_bandCount == count)
    return;
  m_bandCount = count;
  if (m_engine)
    m_engine->resetSmoothing();
  resetValues();
  emit bandCountChanged();
  emit valuesChanged();
}

void HydraSpectrum::setFrameRate(int fps) {
  fps = std::clamp(fps, 1, 240);
  if (m_frameRate == fps)
    return;
  m_frameRate = fps;
  m_timer.setInterval(std::max(1, static_cast<int>(std::lround(1000.0 / fps))));
  emit frameRateChanged();
}

void HydraSpectrum::setLowerCutoff(qreal cutoff) {
  if (qFuzzyCompare(m_lowerCutoff, cutoff))
    return;
  m_lowerCutoff = cutoff;
  emit lowerCutoffChanged();
}

void HydraSpectrum::setUpperCutoff(qreal cutoff) {
  if (qFuzzyCompare(m_upperCutoff, cutoff))
    return;
  m_upperCutoff = cutoff;
  emit upperCutoffChanged();
}

void HydraSpectrum::setNoiseReduction(qreal value) {
  value = std::clamp(value, 0.0, 0.99);
  if (qFuzzyCompare(m_noiseReduction + 1.0, value + 1.0))
    return;
  m_noiseReduction = value;
  emit noiseReductionChanged();
}

void HydraSpectrum::setSmoothing(bool enabled) {
  if (m_smoothing == enabled)
    return;
  m_smoothing = enabled;
  emit smoothingChanged();
}

void HydraSpectrum::tick() {
  if (!m_enabled || !m_hasTarget || !m_engine || !m_engine->running())
    return;
  bool idle = true;
  const bool changed = m_engine->tick(m_bandCount, m_lowerCutoff, m_upperCutoff,
                                      m_noiseReduction, m_smoothing, m_scratch,
                                      idle);
  if (changed) {
    QVariantList values;
    values.reserve(m_bandCount);
    for (int i = 0; i < m_bandCount; ++i)
      values.append(static_cast<double>(m_scratch.at(i)));
    m_values = std::move(values);
    emit valuesChanged();
  }
  if (idle != m_idle) {
    m_idle = idle;
    emit idleChanged();
  }
}
