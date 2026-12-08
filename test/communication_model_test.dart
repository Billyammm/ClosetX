import 'package:closetx/models/account.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('conversation parses fields from the canonical schema', () {
    final conversation = Conversation.fromRow({
      'id': 'conversation-id',
      'shopper_id': 'shopper-id',
      'designer_id': 'designer-id',
      'design_id': 'design-id',
      'last_message': 'Is this available in another size?',
      'updated_at': '2026-12-08T12:00:00Z',
    });

    expect(conversation.garmentId, 'design-id');
    expect(conversation.lastMessage, 'Is this available in another size?');
    expect(conversation.updatedAt, DateTime.utc(2026, 12, 8, 12));
  });

  test('message parses message_text and selected_size', () {
    final message = ChatMessage.fromRow({
      'id': 'message-id',
      'conversation_id': 'conversation-id',
      'sender_id': 'shopper-id',
      'message_text': 'Could you share more details?',
      'selected_size': 'M',
      'created_at': '2026-12-08T12:00:00Z',
    });

    expect(message.message, 'Could you share more details?');
    expect(message.selectedSize, 'M');
  });

  test('question parses public asker and designer reply columns', () {
    final question = DesignQuestion.fromRow({
      'id': 'question-id',
      'design_id': 'design-id',
      'asker_name': 'Guest',
      'question_text': 'Is this made to order?',
      'designer_reply': 'Yes, it is.',
      'replied_at': '2026-12-08T12:00:00Z',
      'created_at': '2026-12-08T11:00:00Z',
    });

    expect(question.authorName, 'Guest');
    expect(question.question, 'Is this made to order?');
    expect(question.answer, 'Yes, it is.');
    expect(question.answeredAt, DateTime.utc(2026, 12, 8, 12));
  });

  test('guest inquiry parses contact_info and resolution state', () {
    final inquiry = GuestInquiry.fromRow({
      'id': 'inquiry-id',
      'design_id': 'design-id',
      'designer_id': 'designer-id',
      'guest_name': 'Guest',
      'contact_info': 'guest@example.com',
      'selected_size': 'L',
      'message': 'Please share the delivery timeline.',
      'is_resolved': true,
      'created_at': '2026-12-08T12:00:00Z',
    });

    expect(inquiry.contact, 'guest@example.com');
    expect(inquiry.selectedSize, 'L');
    expect(inquiry.status, 'resolved');
  });
}
