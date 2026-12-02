import 'package:in_app_review/in_app_review.dart';

import '../core/config/app_config.dart';
import '../core/ports/review_port.dart';

/// The store's rating prompt and listing, through the platform's own API.
class ReviewService implements ReviewPort {
  ReviewService({InAppReview? review}) : _review = review ?? InAppReview.instance;

  final InAppReview _review;

  @override
  Future<bool> isAvailable() => _review.isAvailable();

  @override
  Future<void> requestReview() => _review.requestReview();

  @override
  Future<void> openStoreListing() => _review.openStoreListing(appStoreId: AppConfig.appStoreId.isEmpty ? null : AppConfig.appStoreId);
}
