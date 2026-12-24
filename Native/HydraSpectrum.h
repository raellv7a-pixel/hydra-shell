#pragma once

#include <QObject>
#include <QPointer>
#include <QString>
#include <QTimer>
#include <QVariantList>
#include <QVector>
#include <QtQml/qqmlregistration.h>

#include <memory>

class SpectrumEngine;

// PipeWire-backed audio spectrum for Hydra. Public API matches the
// PwAudioSpectrum type used by SpectrumService and the Control Center.
class HydraSpectrum : public QObject {
  Q_OBJECT
  QML_ELEMENT
  Q_PROPERTY(QObject *node READ node WRITE setNode NOTIFY nodeChanged)
  Q_PROPERTY(bool enabled READ isEnabled WRITE setEnabled NOTIFY enabledChanged)
  Q_PROPERTY(int bandCount READ bandCount WRITE setBandCount NOTIFY bandCountChanged)
  Q_PROPERTY(int frameRate READ frameRate WRITE setFrameRate NOTIFY frameRateChanged)
  Q_PROPERTY(qreal lowerCutoff READ lowerCutoff WRITE setLowerCutoff NOTIFY lowerCutoffChanged)
  Q_PROPERTY(qreal upperCutoff READ upperCutoff WRITE setUpperCutoff NOTIFY upperCutoffChanged)
  Q_PROPERTY(qreal noiseReduction READ noiseReduction WRITE setNoiseReduction NOTIFY noiseReductionChanged)
  Q_PROPERTY(bool smoothing READ smoothing WRITE setSmoothing NOTIFY smoothingChanged)
  Q_PROPERTY(QVariantList values READ values NOTIFY valuesChanged)
  Q_PROPERTY(bool idle READ isIdle NOTIFY idleChanged)

public:
  explicit HydraSpectrum(QObject *parent = nullptr);
  ~HydraSpectrum() override;

  QObject *node() const { return m_node; }
  void setNode(QObject *node);
  bool isEnabled() const { return m_enabled; }
  void setEnabled(bool enabled);
  int bandCount() const { return m_bandCount; }
  void setBandCount(int count);
  int frameRate() const { return m_frameRate; }
  void setFrameRate(int fps);
  qreal lowerCutoff() const { return m_lowerCutoff; }
  void setLowerCutoff(qreal cutoff);
  qreal upperCutoff() const { return m_upperCutoff; }
  void setUpperCutoff(qreal cutoff);
  qreal noiseReduction() const { return m_noiseReduction; }
  void setNoiseReduction(qreal value);
  bool smoothing() const { return m_smoothing; }
  void setSmoothing(bool enabled);
  QVariantList values() const { return m_values; }
  bool isIdle() const { return m_idle; }

signals:
  void nodeChanged();
  void enabledChanged();
  void bandCountChanged();
  void frameRateChanged();
  void lowerCutoffChanged();
  void upperCutoffChanged();
  void noiseReductionChanged();
  void smoothingChanged();
  void valuesChanged();
  void idleChanged();

private:
  void refreshTarget();
  void syncTimer();
  void resetOutput();
  void resetValues();
  void tick();

  QPointer<QObject> m_node;
  bool m_enabled = false;
  int m_bandCount = 64;
  int m_frameRate = 30;
  qreal m_lowerCutoff = 50.0;
  qreal m_upperCutoff = 12000.0;
  qreal m_noiseReduction = 0.77;
  bool m_smoothing = true;
  QVariantList m_values;
  bool m_idle = true;
  bool m_hasTarget = false;
  QString m_target;
  bool m_targetSink = false;
  QTimer m_timer;
  std::unique_ptr<SpectrumEngine> m_engine;
  QVector<float> m_scratch;
};
