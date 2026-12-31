import QtQuick
import QtQuick.Effects
import qs.Commons

// Out of focus while it arrives or leaves: amount goes from 1 to 0.
Item {
  id: soft
  property real amount: 0
  layer.enabled: amount > 0.004 && !Style.reduceMotion
  layer.smooth: true
  layer.effect: MultiEffect { autoPaddingEnabled: false; blurEnabled: true; blurMax: 32; blur: Math.max(0, Math.min(1, soft.amount)) }
}
