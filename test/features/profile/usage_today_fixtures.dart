/// Bodies of `GET /api/users/me/usage/today/` from the route contract.
Map<String, dynamic> usageTodayBody({
  double usage = 0.33,
  bool exceeded = false,
  String plan = 'plus',
  bool unlimited = false,
  String updatedAt = '2026-12-11T10:00:00+00:00',
  double? noaShare = 0.10,
  double? miniappsShare = 0.23,
  double? memoryShare = 0.0,
  double? gameShare = 0.0,
}) {
  return {
    'usage': usage,
    'exceeded': exceeded,
    'plan': plan,
    'unlimited': unlimited,
    'resets_at': '2099-12-12T00:00:00+00:00',
    'updated_at': updatedAt,
    'areas': [
      {
        'key': 'noa',
        'label': 'Noa',
        'share': noaShare,
        'counts': [
          {'count': 4, 'unit': 'chats'},
        ],
        'detail': '4 chats',
      },
      {
        'key': 'miniapps',
        'label': 'Mini-apps',
        'share': miniappsShare,
        'counts': [
          {'count': 1, 'unit': 'mini-apps'},
        ],
        'detail': '1 mini-app',
      },
      {
        'key': 'memory',
        'label': 'Memory',
        'share': memoryShare,
        'counts': [
          {'count': 5, 'unit': 'photos'},
          {'count': 0, 'unit': 'recordings'},
        ],
        'detail': '5 photos',
      },
      {
        'key': 'game',
        'label': 'Game',
        'share': gameShare,
        'counts': [
          {'count': 0, 'unit': 'games'},
        ],
        'detail': null,
      },
    ],
  };
}
