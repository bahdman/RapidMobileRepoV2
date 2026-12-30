import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';

import '../../data/models/json.dart';
import '../../data/models/provider_profile.dart';
import '../../state/marketplace.dart';
import '../widgets/forms.dart';
import '../widgets/ui.dart';
import 'sections.dart';

class BankSection extends StatefulWidget {
  final ProviderProfile profile;
  const BankSection(this.profile, {super.key});

  @override
  State<BankSection> createState() => _BankSectionState();
}

class _BankSectionState extends State<BankSection> {
  PayoutAccounts? _accounts;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final accounts = await context
          .read<Marketplace>()
          .providers
          .bankAccounts();
      if (!mounted) return;
      setState(() {
        _accounts = accounts;
        _error = null;
      });
    } catch (e) {
      if (mounted) setState(() => _error = errorText(e));
    }
  }

  Future<void> _edit() async {
    final saved = await showSheet<bool>(
      context,
      title: _accounts?.current == null
          ? 'Add your bank account'
          : 'Change your bank account',
      text: 'We never ask for your PIN, BVN, card or banking password.',
      builder: (_) => _BankForm(needsCode: widget.profile.isApproved),
    );
    if (saved != true || !mounted) return;
    context.read<Marketplace>().provider.load();
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final accounts = _accounts;
    final change = accounts?.change;
    return MarketScaffold(
      title: ProviderSection.bank.title,
      bottom: accounts == null
          ? null
          : RapidButton(
              text: accounts.current == null
                  ? 'Add bank account'
                  : 'Change bank account',
              onPressed: widget.profile.canEdit ? _edit : null,
            ),
      body: accounts == null
          ? _error == null
                ? const Loading()
                : ErrorView(
                    message: _error!,
                    onRetry: () {
                      setState(() => _error = null);
                      _load();
                    },
                  )
          : ListView(
              padding: EdgeInsets.all(20.w),
              children: [
                EditNotice(widget.profile),
                const Muted(
                  'RAPID uses this account to pay its part of a call-out fee. '
                  'Customers pay you directly and never see it.',
                  size: 14.5,
                ),
                gap(16),
                if (accounts.current == null && change == null)
                  const EmptyView(
                    icon: Icons.account_balance_outlined,
                    title: 'No bank account yet',
                  ),
                if (accounts.current != null) _AccountCard(accounts.current!),
                if (change != null &&
                    change.status != PayoutAccountStatus.replaced) ...[
                  const SectionTitle('New account'),
                  _AccountCard(change),
                  if (change.status == PayoutAccountStatus.waitingForCode)
                    const Note(
                      'It was not confirmed with the code from the email. '
                      'Change the account again to get a new code.',
                      color: Tone.warn,
                    ),
                  if (change.status == PayoutAccountStatus.inReview)
                    const Note(
                      'RAPID keeps the old account until this one is checked. '
                      'Until then, all payouts are under review.',
                    ),
                ],
              ],
            ),
    );
  }
}

class _AccountCard extends StatelessWidget {
  final PayoutAccount account;
  const _AccountCard(this.account);

  @override
  Widget build(BuildContext context) => MarketCard(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const IconBadge(Icons.account_balance_outlined),
            SizedBox(width: 14.w),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Txt.strong(account.bankName),
                  gap(3),
                  Muted('${account.accountName}\n•••• ${account.lastFour}'),
                ],
              ),
            ),
            switch (account.status) {
              PayoutAccountStatus.waitingForCode => const Pill(
                'Not confirmed',
                color: Tone.warn,
              ),
              PayoutAccountStatus.inReview => const Pill(
                'In review',
                color: Tone.warn,
              ),
              PayoutAccountStatus.active => const Pill(
                'Active',
                color: Tone.good,
              ),
              PayoutAccountStatus.rejected => const Pill(
                'Not approved',
                color: Tone.bad,
              ),
              PayoutAccountStatus.replaced => const Pill(
                'Replaced',
                color: Tone.quiet,
              ),
            },
          ],
        ),
        if (account.reason != null) ...[
          gap(10),
          Txt(account.reason!, size: 14, color: Tone.bad),
        ],
      ],
    ),
  );
}

class _BankForm extends StatefulWidget {
  /// Approved providers confirm the change with a code from their email.
  final bool needsCode;
  const _BankForm({required this.needsCode});

  @override
  State<_BankForm> createState() => _BankFormState();
}

class _BankFormState extends State<_BankForm> {
  final _bank = TextEditingController();
  final _name = TextEditingController();
  final _number = TextEditingController();
  final _code = TextEditingController();
  String? _challengeId;

  @override
  void dispose() {
    for (final c in [_bank, _name, _number, _code]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    final problem = _bank.text.trim().isEmpty
        ? 'Enter the name of the bank.'
        : _name.text.trim().isEmpty
        ? 'Enter the name on the account.'
        : _number.text.length != 10
        ? 'The account number has 10 digits.'
        : null;
    if (problem != null) return showGlobalSnackBar(problem, isError: true);
    final Json account = {
      'bankName': _bank.text.trim(),
      'accountName': _name.text.trim(),
      'accountNumber': _number.text,
      'countryCode': 'NG',
      'currency': 'NGN',
    };
    final providers = context.read<Marketplace>().providers;
    if (!widget.needsCode) {
      await providers.setBankAccount(account);
      showGlobalSnackBar('Bank account saved');
      if (mounted) Navigator.pop(context, true);
      return;
    }
    final id = await providers.requestBankChange(account);
    if (mounted) {
      _code.clear();
      setState(() => _challengeId = id);
    }
  }

  Future<void> _confirm() async {
    await context.read<Marketplace>().providers.confirmBankChange(
      _challengeId!,
      _code.text,
    );
    showGlobalSnackBar('RAPID checks the new account now');
    if (mounted) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) => _challengeId != null
      ? Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Field(
              label: 'Code from your email',
              hint: 'We sent it to confirm that this is you.',
              child: Input.number(
                _code,
                maxLength: 6,
                private: true,
                onChanged: (_) => setState(() {}),
              ),
            ),
            AsyncButton(
              text: 'Confirm',
              onPressed: _code.text.length == 6 ? _confirm : null,
            ),
            TextButton(
              onPressed: () => setState(() => _challengeId = null),
              child: const Text('Back, or send a new code'),
            ),
          ],
        )
      : Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Field(
              label: 'Bank',
              child: Input(
                _bank,
                hint: 'e.g. GTBank',
                maxLength: 100,
                capitalization: TextCapitalization.words,
              ),
            ),
            Field(
              label: 'Name on the account',
              child: Input(
                _name,
                maxLength: 150,
                private: true,
                capitalization: TextCapitalization.words,
              ),
            ),
            Field(
              label: 'Account number',
              child: Input.number(_number, maxLength: 10, private: true),
            ),
            if (widget.needsCode)
              const Note(
                'We email you a code first, then RAPID checks the account. '
                'All payouts are under review until then.',
              ),
            AsyncButton(
              text: widget.needsCode ? 'Email me a code' : 'Save',
              onPressed: _save,
            ),
          ],
        );
}
