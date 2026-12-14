/// Glass HUD kind — SET_LAYOUT only when this changes, never to pick a font.
enum HaloDisplayKind {
  idleChrome,
  statusText,
  speech,
  image,
  encounter,
  disconnected,
  sleep,
}

extension HaloDisplayKindLayout on HaloDisplayKind {
  /// Lua layout code (1=Text, 2=Speech, 3=Encounter, 4=Image).
  ///
  /// [sleep] and [disconnected] send nothing on the HUD path.
  int? get layoutCode {
    switch (this) {
      case HaloDisplayKind.idleChrome:
      case HaloDisplayKind.statusText:
        return 1;
      case HaloDisplayKind.speech:
        return 2;
      case HaloDisplayKind.encounter:
        return 3;
      case HaloDisplayKind.image:
        return 4;
      case HaloDisplayKind.disconnected:
      case HaloDisplayKind.sleep:
        return null;
    }
  }

  /// True when this kind shares TextLayout with another text kind.
  bool get isTextLayout {
    return this == HaloDisplayKind.idleChrome ||
        this == HaloDisplayKind.statusText;
  }
}
