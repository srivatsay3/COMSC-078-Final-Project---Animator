//// The drawing Path types produced by the evaluator and rendered by the
//// animator.
////
//// The canvas maps a 1000-wide box centred on the origin onto its full size, and
//// x, y, and thickness are all in those units.

/// A point in world coordinates.
pub type Point {
  Point(x: Float, y: Float)
}

pub type Shape {
  Line(start: Point, end: Point)
  
  // the hue is 0 to 360 on the color wheel (so 0 is red, 120 is green and 240 is blue)
  ColorLine(start: Point, end: Point, hue: Int)
  Circle(center: Point, radius: Float, hue: Int)
  
  // the angles are in degrees
  Arc(center: Point, radius: Float, from_angle: Float, to_angle: Float, hue: Int)
  
  // draws the shape with its color going around the whole color wheel
  Rainbow(shape: Shape)
}

pub type Path {
  // start and end are the times between which the path is
  // drawn: the reveal runs linearly from nothing at start to the complete shape at
  // end. A path with end <= start appears complete the moment it starts.
  
  Path(shape: Shape, start: Float, end: Float, thickness: Float)
}
