// IBC fields of the send form. The older send-form fields that were here
// were unused and had untranslated English text, so they were removed.

import 'package:flutter/material.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/services.dart' show FilteringTextInputFormatter;
import 'package:web_dex/generated/codegen_loader.g.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:komodo_ui_kit/komodo_ui_kit.dart';
import 'package:web_dex/bloc/withdraw_form/withdraw_form_bloc.dart';

class IbcTransferField extends StatelessWidget {
  const IbcTransferField({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<WithdrawFormBloc, WithdrawFormState>(
      builder: (context, state) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                UiSwitcher(
                  value: state.isIbcTransfer,
                  onChanged: (value) {
                    context.read<WithdrawFormBloc>().add(
                      WithdrawFormIbcTransferEnabled(value),
                    );
                  },
                ),
                const SizedBox(width: 10),
                Expanded(child: Text(LocaleKeys.ibcTransferFieldTitle.tr())),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              LocaleKeys.ibcTransferFieldSubtitle.tr(),
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        );
      },
    );
  }
}

class IbcChannelField extends StatelessWidget {
  const IbcChannelField({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<WithdrawFormBloc, WithdrawFormState>(
      builder: (context, state) {
        return UiTextFormField(
          key: const Key('withdraw-ibc-channel-input'),
          labelText: LocaleKeys.ibcChannel.tr(),
          hintText: LocaleKeys.ibcChannelHint.tr(),
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          onChanged: (value) {
            context.read<WithdrawFormBloc>().add(
              WithdrawFormIbcChannelChanged(value ?? ''),
            );
          },
        );
      },
    );
  }
}
