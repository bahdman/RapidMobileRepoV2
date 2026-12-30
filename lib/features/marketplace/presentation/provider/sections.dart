import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:go_router/go_router.dart';
import 'package:rapid_app/core/models/api_error.dart';
import 'package:rapid_app/route_names.dart';

import '../../data/models/json.dart';
import '../../data/models/provider_profile.dart';
import '../../state/marketplace.dart';
import '../../state/provider_cubit.dart';
import '../widgets/ui.dart';
import 'bank_section.dart';
import 'documents_sections.dart';
import 'details_sections.dart';

/// The parts of a provider profile. Each saves on its own.
enum ProviderSection {
  about('About you', 'Name, phone and photo', Icons.person_outline_rounded, {
    'legalName',
    'phoneNumber',
    'facePhoto',
  }),
  work('Where you work', 'Address, distance and fee', Icons.place_outlined, {
    'address',
    'workMode',
    'serviceRadius',
  }),
  identity('Government ID', 'Only RAPID sees it', Icons.badge_outlined, {
    'identityDocument',
  }),
  services('Services', 'What you do, with proof', Icons.build_outlined, {
    'category',
  }),
  photos('Work photos', 'Workshop, tools or vehicle', Icons.photo_outlined, {
    'workshopPhoto',
    'toolsPhoto',
  }),
  hours('Working hours', 'Optional', Icons.schedule_rounded, {}),
  bank(
    'Bank details',
    'Where RAPID pays its part',
    Icons.account_balance_outlined,
    {'bankDetails'},
  ),
  terms('Terms', 'Terms and training', Icons.gavel_rounded, {
    'terms',
    'trainingConsent',
  });

  final String title;
  final String text;
  final IconData icon;

  /// The names in `missing` that this part fills in.
  final Set<String> covers;
  const ProviderSection(this.title, this.text, this.icon, this.covers);

  /// Names of `missing` that this part still needs.
  List<String> open(List<String> missing) =>
      missing.where(covers.contains).toList();
}

const missingLabels = {
  'legalName': 'Your legal name',
  'phoneNumber': 'Phone number',
  'facePhoto': 'Photo of your face',
  'address': 'Address and position',
  'workMode': 'Where you work',
  'serviceRadius': 'How far you travel',
  'identityDocument': 'Government ID',
  'category': 'At least one service',
  'workshopPhoto': 'Photo of your workshop',
  'toolsPhoto': 'Photo of your tools or vehicle',
  'bankDetails': 'Bank details',
  'terms': 'Provider terms',
  'trainingConsent': 'Your answer about training',
};

const changeLabels = {
  'legalFirstName': 'first name',
  'legalLastName': 'last name',
  'businessName': 'business name',
  'phoneNumber': 'phone number',
  'facePhotoFileId': 'face photo',
  'countryCode': 'country',
  'state': 'state',
  'city': 'city',
  'addressLine': 'address',
  'latitude': 'position',
  'longitude': 'position',
  'timeZone': 'time zone',
  'workMode': 'where you work',
  'identityDocument': 'ID',
};

String changeText(Iterable<String> fields) =>
    fields.map((f) => changeLabels[f] ?? 'details').toSet().join(', ');

Future<void> openSection(BuildContext context, ProviderSection section) =>
    context.pushNamed(
      AppRoutes.providerSection,
      pathParameters: {'section': section.name},
    );

/// Loads the profile when a notification opens this screen directly.
class ProviderSectionScreen extends StatefulWidget {
  final ProviderSection section;
  const ProviderSectionScreen({super.key, required this.section});

  @override
  State<ProviderSectionScreen> createState() => _ProviderSectionScreenState();
}

class _ProviderSectionScreenState extends State<ProviderSectionScreen> {
  late final ProviderCubit _cubit = context.read<Marketplace>().provider;

  @override
  void initState() {
    super.initState();
    if (_cubit.state.profile == null) _cubit.load();
  }

  @override
  Widget build(BuildContext context) =>
      BlocBuilder<ProviderCubit, ProviderState>(
        bloc: _cubit,
        builder: (context, state) {
          final profile = state.profile;
          if (profile == null) {
            return MarketScaffold(
              title: widget.section.title,
              body: state.error != null
                  ? ErrorView(
                      message: errorText(state.error!),
                      onRetry: _cubit.load,
                    )
                  : state.isLoaded
                  ? const EmptyView(
                      icon: Icons.person_off_outlined,
                      title: 'You are not a provider yet',
                    )
                  : const Loading(),
            );
          }
          return switch (widget.section) {
            ProviderSection.about => AboutSection(profile),
            ProviderSection.work => WorkSection(profile),
            ProviderSection.identity => IdentitySection(profile),
            ProviderSection.services => ServicesSection(profile),
            ProviderSection.photos => PhotosSection(profile),
            ProviderSection.hours => HoursSection(profile),
            ProviderSection.bank => BankSection(profile),
            ProviderSection.terms => TermsSection(profile),
          };
        },
      );
}

/// Shown above a form when it cannot be saved, or not right away.
class EditNotice extends StatelessWidget {
  final ProviderProfile profile;

  /// Changes on this screen wait for RAPID after approval.
  final bool isReviewed;
  const EditNotice(this.profile, {super.key, this.isReviewed = false});

  @override
  Widget build(BuildContext context) {
    if (!profile.canEdit) {
      return Note(
        profile.status == ProviderStatus.submitted
            ? 'We are reviewing your details, so you cannot change them now.'
            : 'You cannot change your details now.',
        color: Tone.warn,
        icon: Icons.lock_outline_rounded,
      );
    }
    if (!isReviewed || !profile.isApproved) return const SizedBox.shrink();
    return profile.hasPendingChange
        ? const Note(
            'An earlier change is still being reviewed. You can change these '
            'again after that.',
            color: Tone.warn,
            icon: Icons.hourglass_top_rounded,
          )
        : const Note(
            'RAPID checks changes here first. Customers see the old details '
            'until then.',
          );
  }
}

/// Only the entries of [values] that differ from [before].
Json changedOnly(Json before, Json values) => {
  for (final entry in values.entries)
    if (entry.value != before[entry.key]) entry.key: entry.value,
};

/// Saves [changes] and closes the screen.
Future<void> saveProfile(BuildContext context, Json changes) async {
  if (changes.isEmpty) {
    Navigator.pop(context);
    return;
  }
  final market = context.read<Marketplace>();
  await finishSaving(context, () => market.providers.update(changes));
}

/// Runs [save], shows the new profile and says which part has to wait.
Future<void> finishSaving(
  BuildContext context,
  Future<SavedProvider> Function() save,
) async {
  final cubit = context.read<Marketplace>().provider;
  final SavedProvider saved;
  try {
    saved = await save();
  } catch (e) {
    // The status, or what is waiting, is not what this screen thought
    if (ApiError.from(e).statusCode == 409) cubit.load();
    rethrow;
  }
  cubit.show(saved.profile);
  showGlobalSnackBar(
    saved.queued.isEmpty
        ? 'Saved'
        : 'Sent to RAPID to check: ${changeText(saved.queued)}',
  );
  if (context.mounted) Navigator.pop(context);
}

/// A part of the profile in a list, with what it still needs.
class SectionRow extends StatelessWidget {
  final ProviderSection section;
  final ProviderProfile profile;

  /// Only the name, for a profile that is complete.
  final bool brief;
  const SectionRow(this.section, this.profile, {super.key, this.brief = false});

  @override
  Widget build(BuildContext context) {
    final open = section.open(profile.missing);
    final showsProgress = profile.canSubmit;
    final isDone = open.isEmpty && section.covers.isNotEmpty;
    return LinkRow(
      icon: section.icon,
      title: section.title,
      subtitle: showsProgress && open.isNotEmpty
          ? 'Needed: ${open.map((m) => missingLabels[m] ?? m).join(', ')}'
          : brief || (showsProgress && isDone)
          ? null
          : section.text,
      onTap: () => openSection(context, section),
      trailing: showsProgress && isDone
          ? Icon(Icons.check_circle_rounded, color: Tone.good, size: 22.w)
          : null,
    );
  }
}
