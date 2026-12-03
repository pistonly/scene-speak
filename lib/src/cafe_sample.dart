import 'practice.dart';

class CafeSample {
  static const language = PracticeLanguage.english;
  static const level = PracticeLevel.beginner;
  static const scenario = Scenario(
    title: '在咖啡店点单',
    role: '咖啡店员',
    goal: '点一杯拿铁，问问能不能换成燕麦奶。',
    evidence: '拿铁 · 燕麦奶 · 牛角包',
    opening: 'Good morning! What can I get you today?',
    hint: 'I’d like a latte, please.',
  );

  static TurnResult next(List<PracticeTurn> history, String answer) {
    final text = answer.toLowerCase();
    switch (history.length) {
      case 0:
        final mentionsOatMilk = text.contains('oat');
        return TurnResult(
          reply: mentionsOatMilk
              ? 'Of course! Oat milk is one dollar extra. Would you like it hot or iced?'
              : 'Sure! Would you like regular milk or oat milk?',
          hint: mentionsOatMilk
              ? 'I’d like it iced, please.'
              : 'Could I get oat milk instead?',
        );
      case 1:
        return TurnResult(
          reply: text.contains('hot') || text.contains('iced')
              ? 'Got it! Would you like a croissant with that?'
              : 'Of course. Is that for here or to go?',
          hint: text.contains('hot') || text.contains('iced')
              ? 'No, thank you. Just the latte.'
              : 'To go, please.',
        );
      default:
        final toGo = text.contains('to go') || text.contains('takeaway');
        return TurnResult(
          reply: toGo
              ? 'Coming right up! I’ll make that to go.'
              : 'Great, I’ll get your order started!',
          feedback:
              [
                ...history.map((turn) => turn.learner),
                answer,
              ].any((reply) => reply.toLowerCase().contains('oat'))
              ? '你已经提到了燕麦奶。把饮品和改动放进同一句，店员会更容易确认你的订单。'
              : '下次点单时，可以先说想喝什么，再问能不能换燕麦奶。',
          phrase: 'Could I get a latte with oat milk, please?',
          translation: '可以给我一杯燕麦奶拿铁吗？',
        );
    }
  }
}
