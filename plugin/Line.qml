import QtQuick

// A row when flat, a column otherwise, with everything centered across it.
Grid {
  property bool flat: true
  columns: flat ? Math.max(1, visibleChildren.length) : 1
  horizontalItemAlignment: Grid.AlignHCenter
  verticalItemAlignment: Grid.AlignVCenter
}
