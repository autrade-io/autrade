import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:web_dex/generated/codegen_loader.g.dart';
import 'package:web_dex/views/nfts/common/widgets/nft_no_login.dart';

class NftNoChainsEnabled extends StatelessWidget {
  const NftNoChainsEnabled({super.key});

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 300),
          child: NftNoLogin(text: LocaleKeys.auiNftEnableChains.tr()),
        ),
      ],
    );
  }
}
