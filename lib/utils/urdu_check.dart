/// Urdu letters only (Arabic-script letters). Digits, punctuation and Latin letters are not counted.
final RegExp _urduLetter = RegExp(r'[\u0621-\u063A\u0641-\u064A\u066E-\u06D3\u06D5\u06FA-\u06FF\u0750-\u077F\uFB50-\uFDFF\uFE70-\uFEFF]');
final RegExp _latinLetter = RegExp(r'[A-Za-z]');

/// True only if [t] is an Urdu-script sentence: has Urdu letters and no English / Roman-Urdu letters.
/// Numbers alone, English text and Roman Urdu return false.
bool isUrduText(String t) => _urduLetter.hasMatch(t) && !_latinLetter.hasMatch(t);