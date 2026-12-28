import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:web_dex/bloc/taker_form/taker_bloc.dart';
import 'package:web_dex/bloc/taker_form/taker_event.dart';
import 'package:web_dex/bloc/taker_form/taker_state.dart';
import 'package:web_dex/views/dex/simple/form/tables/orders_table/orders_table.dart';
import 'package:web_dex/views/dex/simple/form/tables/picker_dismiss_region.dart';

class TakerOrdersTable extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return BlocSelector<TakerBloc, TakerState, bool>(
      selector: (state) => state.showOrderSelector,
      builder: (context, showOrdersSelector) {
        if (!showOrdersSelector) return const SizedBox();

        // AuTrade: a tap outside the list, or Escape, closes it.
        return PickerDismissRegion(
          onDismiss: () {
            final bloc = context.read<TakerBloc>();
            if (bloc.state.showOrderSelector) {
              bloc.add(TakerOrderSelectorOpen(false));
            }
          },
          child: const OrdersTable(key: Key('taker-orders-table')),
        );
      },
    );
  }
}
