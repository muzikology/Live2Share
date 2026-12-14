import { type User } from "@shared/schema";

export function publicProfile(user: User) {
  const {
    id, username, firstName, lastName, userType, university, studyField,
    yearOfStudy, profileImage, bio, lifestyle, preferences, hobbies,
    sleepSchedule, cleanlinessLevel, noiseLevel, guestPolicy, isVerified,
  } = user;
  return {
    id, username, firstName, lastName, userType, university, studyField,
    yearOfStudy, profileImage, bio, lifestyle, preferences, hobbies,
    sleepSchedule, cleanlinessLevel, noiseLevel, guestPolicy, isVerified,
  };
}
