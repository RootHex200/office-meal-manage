# Office Meals

Android Flutter app for office lunches. Members sign in with their Google account, choose recurring meal days and can change today's meal before 8:30 AM Dhaka time. Admins see the roster and meal count and can override a member's choice after cutoff. The app refreshes every 10 seconds in the foreground and immediately after a change.

## Firebase setup

1. Create a dedicated Firebase project with Cloud Firestore and enable Google in Authentication → Sign-in method. Cloud Functions deployment requires the Blaze plan.
2. Register Android app `com.roothex200.meal_management`. Add SHA-1 and SHA-256 fingerprints for the Android signing certificates you use, including debug and release when applicable.
3. Add each office member in Firestore. Create a document at `members/<lowercase Google email>` with a string `name`, boolean `active: true` and boolean `admin`. Set `admin: true` only for designated admins. Leave the schedule fields absent so the member starts with every day off.
4. From the repository root, deploy with an authenticated Firebase CLI.

   ```sh
   npm --prefix functions ci
   firebase deploy --only functions,firestore:rules --project YOUR_PROJECT_ID
   ```

5. Create a local `firebase-config.json` using the values for the registered Android app in Firebase project settings. Use the **Web** OAuth client ID associated with Firebase Google sign-in for `GOOGLE_SERVER_CLIENT_ID`. The Android Firebase app ID is the `1:...:android:...` value.

   ```json
   {
     "FIREBASE_PROJECT_ID": "your-project-id",
     "FIREBASE_APP_ID": "1:...:android:...",
     "FIREBASE_API_KEY": "your-api-key",
     "FIREBASE_MESSAGING_SENDER_ID": "your-sender-id",
     "GOOGLE_SERVER_CLIENT_ID": "your-web-client-id.apps.googleusercontent.com"
   }
   ```

6. Run the app on an Android device with Google Play services.

   ```sh
   flutter pub get
   flutter run --dart-define-from-file=firebase-config.json
   ```

Schedule edits start the next day. A member's daily choice overrides the schedule, and an admin's choice overrides both for that office date. Each admin change creates an audit record. The Firebase backend checks access and the server-side cutoff for every write.

Run `flutter analyze`, `flutter test` and `npm --prefix functions test` locally.
