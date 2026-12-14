import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noa/features/posts/services/posts_halo_cards.dart';

/// Replies, DMs and the daily post on Halo, one at a time (user scoped:
/// queued cards are this account's).
final postsHaloCardsProvider = Provider<PostsHaloCards>(PostsHaloCards.new);
