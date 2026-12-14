import bcrypt from 'bcrypt';
import { db } from '../db';
import { users, accommodations } from '@shared/schema';

async function seed() {
  try {
    console.log('Seeding database...');

    // create a test landlord
    const passwordHash = await bcrypt.hash('password123', 10);
    const [landlord] = await db.insert(users).values({
      username: 'landlord1',
      email: 'landlord1@example.com',
      password: passwordHash,
      firstName: 'Land',
      lastName: 'Lord',
      userType: 'landlord',
      createdAt: new Date(),
      updatedAt: new Date(),
    }).returning();

    // create a sample accommodation
    const [acc] = await db.insert(accommodations).values({
      title: 'Test House',
      description: 'A test accommodation',
      address: '123 Test St',
      area: 'Test Area',
      city: 'Johannesburg',
      province: 'Gauteng',
      postalCode: '2000',
      monthlyRent: '7500',
      totalRooms: 3,
      availableRooms: 2,
      bathrooms: 1,
      accommodationType: 'house',
      status: 'ACTIVE',
      listingStatus: 'PUBLISHED',
      landlordId: Number(landlord.id),
      createdAt: new Date(),
      updatedAt: new Date(),
    }).returning();

    console.log('Seed complete:', { landlordId: landlord.id, accommodationId: acc.id });
    process.exit(0);
  } catch (err) {
    console.error('Seeding failed', err);
    process.exit(1);
  }
}

seed();
