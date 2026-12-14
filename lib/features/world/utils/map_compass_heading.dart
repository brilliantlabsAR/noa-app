/// Shortest signed delta from [fromDeg] to [toDeg] in (-180, 180].
double mapCompassShortestDeltaDeg(double fromDeg, double toDeg) {
  return ((toDeg - fromDeg + 540) % 360) - 180;
}

/// Clamp a signed heading step so one noisy sample cannot whip the camera.
double mapCompassClampDeltaDeg(double deltaDeg, double maxStepDeg) {
  if (deltaDeg > maxStepDeg) {
    return maxStepDeg;
  }
  if (deltaDeg < -maxStepDeg) {
    return -maxStepDeg;
  }
  return deltaDeg;
}
