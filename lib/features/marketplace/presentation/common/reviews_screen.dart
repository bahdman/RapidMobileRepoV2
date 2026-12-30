import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';

import '../../data/models/social.dart';
import '../../state/marketplace.dart';
import '../widgets/paged_list.dart';
import '../widgets/ui.dart';
import 'social_sheets.dart';

/// What customers wrote about a provider. The provider can answer each once.
class ReviewsScreen extends StatefulWidget {
  final String providerId;
  final String? providerName;

  /// The provider looks at their own.
  final bool isMine;

  const ReviewsScreen({
    super.key,
    required this.providerId,
    this.providerName,
    this.isMine = false,
  });

  @override
  State<ReviewsScreen> createState() => _ReviewsScreenState();
}

class _ReviewsScreenState extends State<ReviewsScreen> {
  ProviderReviews? _summary;

  @override
  Widget build(BuildContext context) {
    final summary = _summary;
    return MarketScaffold(
      title: widget.isMine ? 'My reviews' : 'Reviews',
      body: PagedList<PublicReview>(
        load: (skip) async {
          final page = await context.read<Marketplace>().social.reviews(
            widget.providerId,
            skip: skip,
          );
          if (skip == 0 && mounted) setState(() => _summary = page);
          return page.reviews;
        },
        header: [if (summary != null && summary.count > 0) _Summary(summary)],
        empty: EmptyView(
          icon: Icons.star_outline_rounded,
          title: 'No reviews yet',
          text: widget.isMine
              ? 'Customers can review you after a completed job.'
              : '${widget.providerName ?? 'This provider'} is new here.',
        ),
        itemBuilder: (context, review, reload) => MarketCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(child: Txt.strong(review.firstName, maxLines: 1)),
                  Muted(_monthText(review.month), size: 13),
                  if (widget.isMine)
                    SizedBox(
                      height: 28.w,
                      child: IconButton(
                        padding: EdgeInsets.zero,
                        alignment: Alignment.centerRight,
                        tooltip: 'Report this review',
                        icon: Icon(
                          Icons.flag_outlined,
                          size: 18.w,
                          color: context.mutedColor,
                        ),
                        onPressed: () => showReportSheet(
                          context,
                          target: ReportTarget.review,
                          targetId: review.id,
                        ),
                      ),
                    ),
                ],
              ),
              gap(4),
              Stars(review.rating),
              if (review.comment != null) ...[
                gap(8),
                Txt(review.comment!, height: 1.4),
              ],
              if (review.reply != null)
                ReplyBox(review.reply!)
              else if (widget.isMine) ...[
                gap(8),
                GestureDetector(
                  onTap: () async {
                    if (await showReplySheet(context, review.id)) reload();
                  },
                  child: const Txt.strong(
                    'Reply',
                    size: 14,
                    color: AppColors.primary,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class ReplyBox extends StatelessWidget {
  final String reply;
  const ReplyBox(this.reply, {super.key});

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    margin: EdgeInsets.only(top: 10.h),
    padding: EdgeInsets.all(12.w),
    decoration: BoxDecoration(
      color: context.raisedColor,
      borderRadius: BorderRadius.circular(12.r),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Muted("The provider's reply", size: 12.5),
        gap(2),
        Txt(reply, size: 14, height: 1.4),
      ],
    ),
  );
}

class _Summary extends StatelessWidget {
  final ProviderReviews reviews;
  const _Summary(this.reviews);

  @override
  Widget build(BuildContext context) => MarketCard(
    child: Row(
      children: [
        SizedBox(
          width: 96.w,
          child: Column(
            children: [
              Txt(
                reviews.average?.toStringAsFixed(1) ?? 'New',
                size: 32,
                weight: FontWeight.w700,
              ),
              gap(3),
              Muted(plural(reviews.count, 'review'), size: 13),
            ],
          ),
        ),
        SizedBox(width: 16.w),
        Expanded(
          child: Column(
            children: [
              for (var stars = 5; stars >= 1; stars--)
                Padding(
                  padding: EdgeInsets.symmetric(vertical: 2.h),
                  child: Row(
                    children: [
                      SizedBox(width: 14.w, child: Muted('$stars', size: 12.5)),
                      Expanded(
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(10.r),
                          child: LinearProgressIndicator(
                            value: _count(stars) / reviews.count,
                            minHeight: 6.h,
                            color: AppColors.tertiaryOrange,
                            backgroundColor: context.raisedColor,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ],
    ),
  );

  int _count(int stars) => stars <= reviews.ratingCounts.length
      ? reviews.ratingCounts[stars - 1]
      : 0;
}

/// `2026-12` as "Dec 2026".
String _monthText(String month) {
  final date = DateTime.tryParse('$month-01');
  return date == null ? '' : dateText(date).substring(2);
}
