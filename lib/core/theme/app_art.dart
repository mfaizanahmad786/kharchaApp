/// The illustrated objects, looked up by the same stored icon name that
/// `AppIcons` uses. Names with no drawing fall back to their glyph.
abstract final class AppArt {
  static const _map = <String, String>{
    'groceries': 'groceries',
    'clothing': 'shirt',
    'cafe': 'chai',
    'restaurant': 'handi',
    'transport': 'rickshaw',
    'fuel': 'fuel',
    'car': 'car',
    'home': 'house',
    'rent': 'house',
    'bills': 'bulb',
    'health': 'health',
    'medicine': 'health',
    'education': 'books',
    'books': 'books',
    'entertainment': 'ticket',
    'travel': 'suitcase',
    'vacation': 'suitcase',
    'gift': 'gift',
    'shopping': 'shopping',
    'savings': 'coins',
    'salary': 'coins',
    'business': 'coins',
    'freelance': 'coins',
    'investment': 'coins',
    'bonus': 'gift',
    'refund': 'coins',
    'interest': 'coins',
    'cash': 'coins',
  };

  static String? assetFor(String iconName) {
    final file = _map[iconName];
    return file == null ? null : 'assets/art/$file.webp';
  }
}
