/// Tuning knobs for recognition. Change these if the app matches too eagerly
/// or not eagerly enough.
library;

/// Side length of the square image the model expects.
const int kModelInputSize = 224;

/// Minimum similarity (0 to 1) between the camera view and a taught shot
/// before the app treats it as a match. Raise it if the wrong decoration
/// shows up, lower it if nothing is recognised.
const double kMatchThreshold = 0.55;

/// How far the best decoration must be ahead of the runner-up.
const double kMatchMargin = 0.05;

/// A decoration has to win this many of the last [kSmoothingWindow] frames
/// before its card is shown, which stops the card from flickering.
const int kSmoothingWindow = 5;
const int kSmoothingVotes = 3;

/// Minimum gap between two analysed camera frames.
const Duration kFrameInterval = Duration(milliseconds: 350);

/// Suggested number of shots to teach per decoration.
const int kSuggestedShots = 6;
