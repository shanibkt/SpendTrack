import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../data/models/sms_tracking/bank_sender_model.dart';
import '../../../../data/models/sms_tracking/sms_log_model.dart';
import '../../../../util/app_color.dart';
import '../../../../util/common_methods.dart';
import '../../../widgets/app_button.dart';
import '../../../widgets/app_text_view.dart';
import '../../../widgets/empty_state_widget.dart';

class SupportedSendersSheet extends StatefulWidget {
  final List<BankSenderModel> senders;
  final void Function(String id, bool enabled) onToggle;
  final void Function(String code, String bankName) onAddSender;

  const SupportedSendersSheet({
    super.key,
    required this.senders,
    required this.onToggle,
    required this.onAddSender,
  });

  @override
  State<SupportedSendersSheet> createState() => _SupportedSendersSheetState();
}

class _SupportedSendersSheetState extends State<SupportedSendersSheet> {
  final TextEditingController _codeCtrl = TextEditingController();
  final TextEditingController _bankCtrl = TextEditingController();
  late List<BankSenderModel> _localSenders;
  bool _showAddForm = false;

  @override
  void initState() {
    super.initState();
    _localSenders = List<BankSenderModel>.from(widget.senders);
  }

  @override
  void dispose() {
    _codeCtrl.dispose();
    _bankCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    return Container(
      padding: EdgeInsets.fromLTRB(20.w, 12.h, 20.w, 24.h + bottomInset),
      decoration: BoxDecoration(
        color: AppColor.surface(context),
        borderRadius: BorderRadius.vertical(top: Radius.circular(28.r)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Center(
            child: Container(
              width: 40.w,
              height: 4.h,
              decoration: BoxDecoration(
                color: AppColor.divider(context),
                borderRadius: BorderRadius.circular(10.r),
              ),
            ),
          ),
          SizedBox(height: 16.h),
          Row(
            children: [
              Expanded(
                child: appTextView(
                  'Supported Bank Senders',
                  fontSize: 18.sp,
                  fontWeight: FontWeight.w700,
                  color: AppColor.primaryText(context),
                ),
              ),
              appButton(
                onPressed: () => setState(() => _showAddForm = !_showAddForm),
                label: _showAddForm ? 'Close' : 'Add Sender',
                variant: AppButtonVariant.secondary,
                height: 36.h,
                padding: EdgeInsets.symmetric(horizontal: 12.w),
                fontSize: 12.sp,
              ),
            ],
          ),
          if (_showAddForm) ...[
            SizedBox(height: 12.h),
            Container(
              padding: EdgeInsets.all(12.w),
              decoration: BoxDecoration(
                color: AppColor.background(context),
                borderRadius: BorderRadius.circular(14.r),
              ),
              child: Column(
                children: [
                  TextField(
                    controller: _codeCtrl,
                    textCapitalization: TextCapitalization.characters,
                    style: TextStyle(
                      fontSize: 13.sp,
                      color: AppColor.primaryText(context),
                    ),
                    decoration: const InputDecoration(
                      labelText: 'Sender Code (e.g., CANBNK)',
                      isDense: true,
                    ),
                  ),
                  SizedBox(height: 8.h),
                  TextField(
                    controller: _bankCtrl,
                    style: TextStyle(
                      fontSize: 13.sp,
                      color: AppColor.primaryText(context),
                    ),
                    decoration: const InputDecoration(
                      labelText: 'Bank Name (e.g., Canara Bank)',
                      isDense: true,
                    ),
                  ),
                  SizedBox(height: 10.h),
                  appButton(
                    onPressed: () {
                      widget.onAddSender(_codeCtrl.text, _bankCtrl.text);
                      Navigator.of(context).pop();
                    },
                    label: 'Save Sender ID',
                    width: double.infinity,
                    height: 42.h,
                  ),
                ],
              ),
            ),
          ],
          SizedBox(height: 12.h),
          ConstrainedBox(
            constraints: BoxConstraints(maxHeight: 360.h),
            child: ListView.separated(
              shrinkWrap: true,
              itemCount: _localSenders.length,
              separatorBuilder: (_, _) => Divider(height: 1.h),
              itemBuilder: (_, i) {
                final sender = _localSenders[i];
                return Padding(
                  padding: EdgeInsets.symmetric(vertical: 8.h),
                  child: Row(
                    children: [
                      Container(
                        padding: EdgeInsets.symmetric(
                          horizontal: 9.w,
                          vertical: 5.h,
                        ),
                        decoration: BoxDecoration(
                          color: AppColor.blueTint(context),
                          borderRadius: BorderRadius.circular(8.r),
                        ),
                        child: appTextView(
                          sender.senderCode,
                          fontSize: 11.5.sp,
                          fontWeight: FontWeight.w700,
                          color: AppColor.premiumBlue,
                        ),
                      ),
                      SizedBox(width: 12.w),
                      Expanded(
                        child: appTextView(
                          sender.bankName,
                          fontSize: 13.5.sp,
                          fontWeight: FontWeight.w500,
                          color: AppColor.primaryText(context),
                        ),
                      ),
                      Switch(
                        value: sender.isEnabled,
                        activeThumbColor: AppColor.electricEmerald,
                        onChanged: (val) {
                          if (sender.id == null) return;
                          setState(() {
                            _localSenders[i] = sender.copyWith(isEnabled: val);
                          });
                          widget.onToggle(sender.id!, val);
                        },
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class UnrecognizedSmsSheet extends StatelessWidget {
  final List<SmsLogModel> logs;

  const UnrecognizedSmsSheet({super.key, required this.logs});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.fromLTRB(20.w, 12.h, 20.w, 24.h),
      decoration: BoxDecoration(
        color: AppColor.surface(context),
        borderRadius: BorderRadius.vertical(top: Radius.circular(28.r)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Center(
            child: Container(
              width: 40.w,
              height: 4.h,
              decoration: BoxDecoration(
                color: AppColor.divider(context),
                borderRadius: BorderRadius.circular(10.r),
              ),
            ),
          ),
          SizedBox(height: 16.h),
          appTextView(
            'Unrecognized Bank Messages',
            fontSize: 18.sp,
            fontWeight: FontWeight.w700,
            color: AppColor.primaryText(context),
          ),
          SizedBox(height: 4.h),
          appTextView(
            'Messages from bank senders that could not be converted to settled transactions.',
            fontSize: 12.sp,
            color: AppColor.secondaryText(context),
          ),
          SizedBox(height: 14.h),
          if (logs.isEmpty)
            const EmptyStateWidget(
              icon: Icons.mark_chat_read_outlined,
              title: 'All clear!',
              message: 'No unrecognized messages found in recent scans.',
            )
          else
            ConstrainedBox(
              constraints: BoxConstraints(maxHeight: 380.h),
              child: ListView.separated(
                shrinkWrap: true,
                itemCount: logs.length,
                separatorBuilder: (_, _) => SizedBox(height: 10.h),
                itemBuilder: (_, i) {
                  final log = logs[i];
                  return Container(
                    padding: EdgeInsets.all(14.w),
                    decoration: BoxDecoration(
                      color: AppColor.background(context),
                      borderRadius: BorderRadius.circular(16.r),
                      border: Border.all(color: AppColor.divider(context)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            appTextView(
                              log.senderId,
                              fontSize: 12.sp,
                              fontWeight: FontWeight.w700,
                              color: AppColor.premiumBlue,
                            ),
                            appTextView(
                              CommonMethods.formatDateTime(log.receivedAt),
                              fontSize: 10.5.sp,
                              color: AppColor.secondaryText(context),
                            ),
                          ],
                        ),
                        SizedBox(height: 6.h),
                        appTextView(
                          log.body,
                          fontSize: 12.sp,
                          color: AppColor.primaryText(context),
                          height: 1.4,
                        ),
                        if (log.failureReason != null) ...[
                          SizedBox(height: 6.h),
                          appTextView(
                            'Reason: ${log.failureReason!}',
                            fontSize: 11.sp,
                            fontWeight: FontWeight.w600,
                            color: AppColor.warningAmber,
                          ),
                        ],
                      ],
                    ),
                  );
                },
              ),
            ),
        ],
      ),
    );
  }
}

class TestSmsParserSheet extends StatefulWidget {
  final void Function(String sender, String body, bool save) onSubmit;

  const TestSmsParserSheet({super.key, required this.onSubmit});

  @override
  State<TestSmsParserSheet> createState() => _TestSmsParserSheetState();
}

class _TestSmsParserSheetState extends State<TestSmsParserSheet> {
  final TextEditingController _senderCtrl = TextEditingController(
    text: 'AD-HDFCBK',
  );
  final TextEditingController _bodyCtrl = TextEditingController(
    text: 'INR 520.00 debited from HDFC Bank A/c XX4821 via UPI to Starbucks Coffee. Ref 4352819902.',
  );

  @override
  void dispose() {
    _senderCtrl.dispose();
    _bodyCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    return Container(
      padding: EdgeInsets.fromLTRB(20.w, 12.h, 20.w, 24.h + bottomInset),
      decoration: BoxDecoration(
        color: AppColor.surface(context),
        borderRadius: BorderRadius.vertical(top: Radius.circular(28.r)),
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 40.w,
                height: 4.h,
                decoration: BoxDecoration(
                  color: AppColor.divider(context),
                  borderRadius: BorderRadius.circular(10.r),
                ),
              ),
            ),
            SizedBox(height: 16.h),
            appTextView(
              'Test & Parse Bank SMS',
              fontSize: 18.sp,
              fontWeight: FontWeight.w700,
              color: AppColor.primaryText(context),
            ),
            SizedBox(height: 4.h),
            appTextView(
              'Verify SpendTrack\'s offline regex parser with any Indian bank SMS format.',
              fontSize: 12.sp,
              color: AppColor.secondaryText(context),
            ),
            SizedBox(height: 14.h),
            TextField(
              controller: _senderCtrl,
              style: TextStyle(
                fontSize: 13.sp,
                color: AppColor.primaryText(context),
              ),
              decoration: InputDecoration(
                labelText: 'Sender ID',
                filled: true,
                fillColor: AppColor.background(context),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14.r),
                ),
              ),
            ),
            SizedBox(height: 12.h),
            TextField(
              controller: _bodyCtrl,
              maxLines: 3,
              style: TextStyle(
                fontSize: 13.sp,
                color: AppColor.primaryText(context),
              ),
              decoration: InputDecoration(
                labelText: 'SMS Message Text',
                filled: true,
                fillColor: AppColor.background(context),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14.r),
                ),
              ),
            ),
            SizedBox(height: 16.h),
            appButton(
              onPressed: () {
                widget.onSubmit(_senderCtrl.text, _bodyCtrl.text, true);
                Navigator.of(context).pop();
              },
              label: 'Parse & Save Offline',
              icon: Icons.auto_awesome_rounded,
              width: double.infinity,
            ),
          ],
        ),
      ),
    );
  }
}
