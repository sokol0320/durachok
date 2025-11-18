import 'dart:math';
import 'package:flutter/material.dart';

void main() {
  runApp(const MaterialApp(
    debugShowCheckedModeBanner: false,
    home: DurakGameScreen(),
  ));
}

// --- Модели данных ---

enum Suit { hearts, diamonds, clubs, spades }

enum Rank { six, seven, eight, nine, ten, jack, queen, king, ace }

class GameCard {
  final Suit suit;
  final Rank rank;

  const GameCard({required this.suit, required this.rank});

  @override
  String toString() => '${rank.name} of ${suit.name}';

  // Вес карты для сравнения
  int get value => rank.index;

  String get rankSymbol {
    switch (rank) {
      case Rank.six: return '6';
      case Rank.seven: return '7';
      case Rank.eight: return '8';
      case Rank.nine: return '9';
      case Rank.ten: return '10';
      case Rank.jack: return 'J';
      case Rank.queen: return 'Q';
      case Rank.king: return 'K';
      case Rank.ace: return 'A';
    }
  }

  String get suitSymbol {
    switch (suit) {
      case Suit.hearts: return '♥';
      case Suit.diamonds: return '♦';
      case Suit.clubs: return '♣';
      case Suit.spades: return '♠';
    }
  }

  Color get color => (suit == Suit.hearts || suit == Suit.diamonds) ? Colors.red : Colors.black;
}

// --- Виджет Игрового Экрана ---

class DurakGameScreen extends StatefulWidget {
  const DurakGameScreen({Key? key}) : super(key: key);

  @override
  State<DurakGameScreen> createState() => _DurakGameScreenState();
}

class _DurakGameScreenState extends State<DurakGameScreen> {
  // Состояние игры
  List<GameCard> deck = [];
  List<GameCard> playerHand = [];
  List<GameCard> botHand = [];
  Map<GameCard, GameCard?> table = {}; // Ключ - атака, Значение - защита

  late Suit trumpSuit;
  GameCard? visibleTrumpCard;

  bool isPlayerTurn = true; // true = игрок атакует, false = игрок защищается
  bool isGameOver = false;
  String statusMessage = "";

  @override
  void initState() {
    super.initState();
    startNewGame();
  }

  void startNewGame() {
    setState(() {
      // 1. Создаем колоду (36 карт)
      deck = [];
      for (var suit in Suit.values) {
        for (var rank in Rank.values) {
          deck.add(GameCard(suit: suit, rank: rank));
        }
      }
      deck.shuffle();

      // 2. Определяем козырь (последняя карта)
      visibleTrumpCard = deck.first; // В визуализации обычно кладут под низ
      trumpSuit = visibleTrumpCard!.suit;

      // 3. Раздача
      playerHand = [];
      botHand = [];
      table = {};
      drawCards();

      // Определение первого хода (у кого младший козырь) - упрощенно всегда игрок для теста
      isPlayerTurn = true;
      isGameOver = false;
      statusMessage = "Ваш ход! Атакуйте.";
    });
  }

  // Добор карт до 6
  void drawCards() {
    while (playerHand.length < 6 && deck.isNotEmpty) {
      playerHand.add(deck.removeLast());
    }
    while (botHand.length < 6 && deck.isNotEmpty) {
      botHand.add(deck.removeLast());
    }
    _sortHand(playerHand);
  }

  void _sortHand(List<GameCard> hand) {
    hand.sort((a, b) {
      if (a.suit == trumpSuit && b.suit != trumpSuit) return 1;
      if (a.suit != trumpSuit && b.suit == trumpSuit) return -1;
      if (a.suit == b.suit) return a.value.compareTo(b.value);
      return a.suit.index.compareTo(b.suit.index);
    });
  }

  // --- Логика Игрока ---

  void onPlayerCardTap(GameCard card) {
    if (isGameOver) return;

    if (isPlayerTurn) {
      // Игрок АТАКУЕТ
      if (table.isEmpty) {
        // Первая атака - любой картой
        _playerAttack(card);
      } else {
        // Подкидывание: ранг должен совпадать с картами на столе
        bool canToss = table.keys.any((k) => k.rank == card.rank) ||
            table.values.where((v) => v != null).any((v) => v!.rank == card.rank);

        if (canToss) {
          _playerAttack(card);
        } else {
          _showSnack("Эту карту нельзя подкинуть");
        }
      }
    } else {
      // Игрок ЗАЩИЩАЕТСЯ
      // Находим карту атаки, которую еще не отбили
      GameCard? targetAttack;
      for (var entry in table.entries) {
        if (entry.value == null) {
          targetAttack = entry.key;
          break;
        }
      }

      if (targetAttack != null) {
        if (_canBeat(attack: targetAttack, defense: card)) {
          setState(() {
            playerHand.remove(card);
            table[targetAttack!] = card;
          });
          // Проверяем, отбились ли мы полностью
          if (table.values.every((v) => v != null)) {
            statusMessage = "Отбито! Ждите хода бота...";
            // Даем паузу перед решением бота
            Future.delayed(const Duration(milliseconds: 1000), _botFinishTurnOrToss);
          }
        } else {
          _showSnack("Этой картой нельзя побить");
        }
      }
    }
  }

  void _playerAttack(GameCard card) {
    setState(() {
      playerHand.remove(card);
      table[card] = null;
      statusMessage = "Бот думает...";
    });
    Future.delayed(const Duration(milliseconds: 1000), _botDefend);
  }

  // Игрок нажимает "Бито" (когда атаковал)
  void onPlayerPass() {
    if (!isPlayerTurn) return;
    if (table.isEmpty) return;

    bool allBeaten = table.values.every((v) => v != null);

    if (allBeaten) {
      endTurn(cleanTable: true);
    } else {
      _showSnack("Бот еще не отбился!");
    }
  }

  // Игрок нажимает "Беру" (когда защищается)
  void onPlayerTake() {
    if (isPlayerTurn) return;

    // Забираем всё со стола
    setState(() {
      playerHand.addAll(table.keys);
      playerHand.addAll(table.values.whereType<GameCard>());
      table.clear();
      statusMessage = "Вы взяли карты. Ход бота.";
      drawCards(); // Добор из колоды
      isPlayerTurn = false; // Ход остается у бота (он атакует снова)
    });
    Future.delayed(const Duration(milliseconds: 1000), _botAttack);
  }

  // --- Логика Бота ---

  void _botDefend() {
    if (isGameOver) return;

    GameCard? attackCard;
    for (var entry in table.entries) {
      if (entry.value == null) {
        attackCard = entry.key;
        break;
      }
    }

    if (attackCard == null) return; // Всё отбито

    GameCard? bestDefense;
    int bestValue = 999;

    for (var card in botHand) {
      if (_canBeat(attack: attackCard, defense: card)) {
        int val = card.value;
        if (card.suit == trumpSuit) val += 100;

        if (val < bestValue) {
          bestValue = val;
          bestDefense = card;
        }
      }
    }

    setState(() {
      if (bestDefense != null) {
        botHand.remove(bestDefense);
        table[attackCard!] = bestDefense;
        statusMessage = "Бот отбился. Ваш ход.";
      } else {
        // Бот берет
        statusMessage = "Бот берет!";
        botHand.addAll(table.keys);
        botHand.addAll(table.values.whereType<GameCard>());
        table.clear();
        drawCards();
        isPlayerTurn = true; // Ход переходит к игроку
      }
    });

    _checkWinCondition();
  }

  void _botAttack() {
    if (isGameOver) return;

    if (botHand.isEmpty) {
      endTurn(cleanTable: true);
      return;
    }

    _sortHand(botHand);

    GameCard? attackCard;

    if (table.isEmpty) {
      attackCard = botHand.first;
    } else {
      for (var card in botHand) {
        bool canToss = table.keys.any((k) => k.rank == card.rank) ||
            table.values.where((v) => v != null).any((v) => v!.rank == card.rank);
        if (canToss) {
          attackCard = card;
          break;
        }
      }
    }

    if (attackCard != null) {
      setState(() {
        botHand.remove(attackCard!);
        table[attackCard!] = null;
        statusMessage = "Бот атакует!";
      });
    } else {
      setState(() {
        statusMessage = "Бот сказал: Бито.";
      });
      Future.delayed(const Duration(milliseconds: 1000), () {
        endTurn(cleanTable: true);
      });
    }
  }

  void _botFinishTurnOrToss() {
    // Упрощение: бот всегда пасует, если игрок отбился
    setState(() {
      statusMessage = "Бот не подкидывает. Бито.";
    });
    Future.delayed(const Duration(milliseconds: 800), () {
      endTurn(cleanTable: true);
    });
  }

  // --- Общая механика ---

  bool _canBeat({required GameCard attack, required GameCard defense}) {
    if (attack.suit == defense.suit) {
      return defense.value > attack.value;
    }
    if (defense.suit == trumpSuit && attack.suit != trumpSuit) {
      return true;
    }
    return false;
  }

  void endTurn({required bool cleanTable}) {
    setState(() {
      if (cleanTable) {
        table.clear();
      }
      drawCards();
      _checkWinCondition();

      if (isGameOver) return;

      isPlayerTurn = !isPlayerTurn;
      statusMessage = isPlayerTurn ? "Ваш ход" : "Ход бота";

      if (!isPlayerTurn) {
        Future.delayed(const Duration(milliseconds: 1000), _botAttack);
      }
    });
  }

  void _checkWinCondition() {
    if (deck.isEmpty) {
      if (playerHand.isEmpty) {
        isGameOver = true;
        statusMessage = "ПОБЕДА!";
        _showWinDialog("Вы выиграли!");
      } else if (botHand.isEmpty) {
        isGameOver = true;
        statusMessage = "ВЫ ПРОИГРАЛИ";
        _showWinDialog("Бот выиграл!");
      }
    }
  }

  void _showWinDialog(String title) {
    showDialog(context: context, builder: (_) => AlertDialog(
      title: Text(title),
      content: const Text("Сыграем еще раз?"),
      actions: [
        TextButton(onPressed: () {
          Navigator.pop(context);
          startNewGame();
        }, child: const Text("Да"))
      ],
    ));
  }

  void _showSnack(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg), duration: const Duration(milliseconds: 500)));
  }

  // --- UI Рендеринг ---

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.green[800],
      appBar: AppBar(
        title: Text(statusMessage),
        backgroundColor: Colors.green[900],
        elevation: 0,
        actions: [
          IconButton(onPressed: startNewGame, icon: const Icon(Icons.refresh))
        ],
      ),
      body: Column(
        children: [
          // 1. Рука Бота
          Container(
            height: 100,
            padding: const EdgeInsets.all(8),
            alignment: Alignment.center,
            child: ListView.builder(
              scrollDirection: Axis.horizontal,
              shrinkWrap: true,
              itemCount: botHand.length,
              itemBuilder: (context, index) => _buildCardBack(),
            ),
          ),

          // 2. Игровой стол (Центр)
          Expanded(
            child: Center(
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  // Колода и козырь
                  if (deck.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(right: 20),
                      child: Stack(
                        clipBehavior: Clip.none,
                        alignment: Alignment.center,
                        children: [
                          // Козырь
                          Transform.rotate(
                            angle: pi / 2,
                            child: _buildCardWidget(visibleTrumpCard!, small: true),
                          ),
                          // Колода
                          if (deck.length > 1)
                            Padding(
                              padding: const EdgeInsets.only(left: 50),
                              child: _buildCardBack(label: "${deck.length}"),
                            ),
                        ],
                      ),
                    ),

                  // Пары карт на столе
                  Flexible(
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: table.entries.map((e) {
                          return Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 4.0),
                            child: Stack(
                              children: [
                                Padding(
                                  padding: const EdgeInsets.only(top: 0),
                                  child: _buildCardWidget(e.key),
                                ),
                                if (e.value != null)
                                  Padding(
                                    padding: const EdgeInsets.only(top: 20, left: 10),
                                    child: _buildCardWidget(e.value!),
                                  ),
                              ],
                            ),
                          );
                        }).toList(),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),

          // 3. Кнопки действий
          if (!isGameOver)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  if (isPlayerTurn && table.isNotEmpty)
                    ElevatedButton(
                      onPressed: onPlayerPass,
                      style: ElevatedButton.styleFrom(backgroundColor: Colors.grey),
                      child: const Text("БИТО"),
                    ),
                  if (!isPlayerTurn)
                    ElevatedButton(
                      onPressed: onPlayerTake,
                      style: ElevatedButton.styleFrom(backgroundColor: Colors.orange),
                      child: const Text("БЕРУ"),
                    ),
                ],
              ),
            ),

          // 4. Рука Игрока
          Container(
            height: 140,
            padding: const EdgeInsets.all(8),
            child: ListView.builder(
              scrollDirection: Axis.horizontal,
              itemCount: playerHand.length,
              itemBuilder: (context, index) {
                final card = playerHand[index];
                // ИСПРАВЛЕНИЕ ЗДЕСЬ:
                // Убран Padding с отрицательным значением.
                // Используем Transform.translate для эффекта наложения (веера).
                return Transform.translate(
                  offset: Offset(index > 0 ? -20.0 : 0.0, 0.0), // Сдвиг влево для всех кроме первой
                  child: GestureDetector(
                    onTap: () => onPlayerCardTap(card),
                    child: _buildCardWidget(card),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCardWidget(GameCard card, {bool small = false}) {
    return Container(
      width: small ? 60 : 80,
      height: small ? 90 : 120,
      // Небольшой отступ внутри самого виджета карты, чтобы они не слипались намертво
      margin: const EdgeInsets.symmetric(horizontal: 2),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: Colors.black, width: 1),
        boxShadow: const [BoxShadow(color: Colors.black26, blurRadius: 4, offset: Offset(2, 2))],
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(card.rankSymbol, style: TextStyle(fontSize: small ? 16 : 22, fontWeight: FontWeight.bold, color: card.color)),
          Text(card.suitSymbol, style: TextStyle(fontSize: small ? 24 : 32, color: card.color)),
        ],
      ),
    );
  }

  Widget _buildCardBack({String? label}) {
    return Container(
      width: 60,
      height: 90,
      margin: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: Colors.blue[900],
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: Colors.white, width: 2),
      ),
      child: Center(
        child: label != null
            ? Text(label, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold))
            : const Icon(Icons.pattern, color: Colors.white30),
      ),
    );
  }
}