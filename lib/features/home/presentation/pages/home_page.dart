import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:live2share/core/theme/app_theme.dart';

class HomePage extends StatelessWidget {
  const HomePage({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      body: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              color: const Color(0xFFE8F1EB),
              child: SafeArea(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.all(8),
                                decoration: BoxDecoration(
                                  color: AppTheme.primaryColor,
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: const Icon(
                                  Icons.roofing_rounded,
                                  color: Colors.white,
                                  size: 24,
                                ),
                              ),
                              const SizedBox(width: 12),
                              Text(
                                'Live2Share',
                                style: theme.textTheme.headlineSmall?.copyWith(
                                  color: AppTheme.inkColor,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ],
                          ),
                          IconButton(
                            onPressed: () => context.push('/profile'),
                            icon: const Icon(
                              Icons.person_outline,
                              color: AppTheme.inkColor,
                              size: 28,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 38),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 7),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: const Text(
                          'PROPERTY + PEOPLE + COMPATIBILITY',
                          style: TextStyle(
                            color: AppTheme.primaryColor,
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.6,
                          ),
                        ),
                      ),
                      const SizedBox(height: 18),
                      Text(
                        'Find your space.\nMeet the right people.',
                        style: theme.textTheme.displaySmall?.copyWith(
                          color: AppTheme.inkColor,
                          fontWeight: FontWeight.w800,
                          height: 1.08,
                          letterSpacing: -1,
                        ),
                      ),
                      const SizedBox(height: 16),
                      Text(
                        'Discover rentals and shared homes across Johannesburg, then match with compatible roommates before you move.',
                        style: theme.textTheme.bodyLarge?.copyWith(
                          color: const Color(0xFF49635D),
                          height: 1.5,
                        ),
                      ),
                      const SizedBox(height: 28),
                      SizedBox(
                        width: double.infinity,
                        child: ElevatedButton.icon(
                          onPressed: () => context.push('/accommodations'),
                          icon: const Icon(Icons.search_rounded),
                          label: const Text('Explore places'),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(24.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'What are you looking for?',
                    style: theme.textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Start with the journey that matters to you today.',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: Colors.grey[600],
                    ),
                  ),
                  const SizedBox(height: 22),
                  _buildJourneyCard(
                    context: context,
                    icon: Icons.apartment_rounded,
                    title: 'Find a place',
                    description:
                        'Browse available rental properties.',
                    action: 'Explore properties',
                    onTap: () => context.push('/accommodations'),
                  ),
                  const SizedBox(height: 12),
                  _buildJourneyCard(
                    context: context,
                    icon: Icons.bed_outlined,
                    title: 'Find a room',
                    description: 'Explore available rooms and shared homes.',
                    action: 'Explore rooms',
                    onTap: () => context.push('/accommodations?rooms=true'),
                  ),
                  const SizedBox(height: 12),
                  _buildJourneyCard(
                    context: context,
                    icon: Icons.people_alt_rounded,
                    title: 'Find a roommate',
                    description:
                        'Compare lifestyle preferences and compatibility.',
                    action: 'See my matches',
                    onTap: () => context.push('/roommates'),
                  ),
                  const SizedBox(height: 12),
                  _buildJourneyCard(
                    context: context,
                    icon: Icons.add_home_work_rounded,
                    title: 'List a property',
                    description: 'Advertise your property and manage enquiries.',
                    action: 'Create a listing',
                    onTap: () => context.push('/list-accommodation'),
                  ),
                ],
              ),
            ),
            Container(
              margin: const EdgeInsets.fromLTRB(24, 0, 24, 32),
              padding: const EdgeInsets.all(22),
              decoration: const BoxDecoration(
                color: AppTheme.inkColor,
                borderRadius: BorderRadius.all(Radius.circular(24)),
              ),
              child: const Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(Icons.verified_user_rounded,
                          color: Color(0xFF8FD3B8)),
                      SizedBox(width: 10),
                      Text(
                        'Designed for safer sharing',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                  SizedBox(height: 12),
                  Text(
                    'Verification badges show what was checked, private messaging protects contact details, and compatibility scores measure preferences—not personal safety.',
                    style: TextStyle(color: Color(0xFFD5E3DE), height: 1.5),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildJourneyCard({
    required BuildContext context,
    required IconData icon,
    required String title,
    required String description,
    required String action,
    required VoidCallback onTap,
  }) {
    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(13),
                decoration: BoxDecoration(
                  color: const Color(0xFFE8F1EB),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Icon(icon, color: AppTheme.primaryColor, size: 27),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                          fontSize: 17, fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 5),
                    Text(
                      description,
                      style: TextStyle(color: Colors.grey[650], height: 1.35),
                    ),
                    const SizedBox(height: 9),
                    Text(
                      action,
                      style: const TextStyle(
                        color: AppTheme.primaryColor,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
              const Icon(Icons.arrow_forward_rounded,
                  color: AppTheme.primaryColor),
            ],
          ),
        ),
      ),
    );
  }
}
