/// Coerces types on `GET/PATCH /api/users/me/` JSON (camelCase from API).
Map<String, dynamic> normalizeUserProfileApiJson(Map<String, dynamic> json) {
  final out = Map<String, dynamic>.from(json);

  final step = out['userOnboardingStep'];
  if (step != null) {
    out['userOnboardingStep'] = step.toString();
  }

  final lang = out['languageCode'];
  final selectedLang = out['selectedLanguage'];
  if ((lang == null || lang.toString().isEmpty) &&
      selectedLang != null &&
      selectedLang.toString().isNotEmpty) {
    out['languageCode'] = selectedLang.toString();
  }

  final loc = out['location'];
  if (loc is Map<String, dynamic>) {
    final lat = loc['latitude'];
    final lng = loc['longitude'];
    if (lat is num) {
      out['latitude'] ??= lat.toDouble();
    }
    if (lng is num) {
      out['longitude'] ??= lng.toDouble();
    }
  }

  final levelRaw = out['level'];
  if (levelRaw is num) {
    out['level'] = levelRaw.toInt();
  }

  final growthPointsRaw = out['growthPointsToNextLevel'];
  if (growthPointsRaw is num) {
    out['growthPointsToNextLevel'] = growthPointsRaw.toDouble();
  } else if (growthPointsRaw != null) {
    out['growthPointsToNextLevel'] = double.tryParse(
      growthPointsRaw.toString(),
    );
  }

  final intoRaw = out['pointsIntoCurrentLevel'];
  if (intoRaw is num) {
    out['pointsIntoCurrentLevel'] = intoRaw.toDouble();
  } else if (intoRaw != null) {
    out['pointsIntoCurrentLevel'] = double.tryParse(intoRaw.toString());
  }

  final characterBioRaw = out['characterBio'] ?? out['character_bio'];
  if (characterBioRaw == null) {
    out['characterBio'] = '';
  } else if (characterBioRaw is! String) {
    out['characterBio'] = characterBioRaw.toString().trim();
  } else {
    out['characterBio'] = characterBioRaw.trim();
  }
  out['character_bio'] = out['characterBio'];

  final growthRaw = out['growth'];
  if (growthRaw is num) {
    out['growth'] = growthRaw.toDouble();
  } else if (growthRaw != null) {
    out['growth'] = double.tryParse(growthRaw.toString());
  }

  final rankRaw = out['rank'];
  if (rankRaw is num) {
    out['rank'] = rankRaw.toInt();
  } else if (rankRaw != null) {
    out['rank'] = int.tryParse(rankRaw.toString());
  }

  final avatarImages = out['avatarImages'];
  if (avatarImages is Map) {
    out['avatarImages'] = Map<String, dynamic>.from(avatarImages);
  }

  for (final key in [
    'voice',
    'selectedVoice',
    'avatarName',
    'planExpiry',
    'timezone',
    'createdAt',
  ]) {
    final value = out[key];
    if (value != null && value is! String) {
      out[key] = value.toString();
    }
  }

  return out;
}
