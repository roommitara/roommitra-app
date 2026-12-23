# RoomMitra: Play Store taiyari checklist

Ye file sirf aapke (owner) kaam ke liye hai. App ke code se iska koi lena-dena nahi.
Aakhri update: 23 December 2026.

## 0. Kya ban chuka hai

| Cheez | Kahan | Status |
|---|---|---|
| Privacy policy (Hindi + English) | `docs/privacy.html` | Likhi hui. Public link ke liye GitHub Pages on karna baaki (step 1) |
| Khata hatane ka page (Play ko web link chahiye) | `docs/delete-account.html` | Likha hua. Pages on hone par chalega |
| Signed AAB banane ka workflow | `.github/workflows/build-aab.yml` | Bana hua. Upload key ke 4 secrets baaki (step 2) |
| Purana APK workflow | `.github/workflows/build.yml` | Bilkul nahi chheda |

## 1. Privacy policy ko public link dena (GitHub Pages)

Repo `roommitara/roommitra-app` mein, **roommitara wale GitHub account se login karke**:

1. Settings -> Pages
2. Source: **Deploy from a branch**
3. Branch: **main**, folder: **/docs** -> Save
4. 1-2 minute baad ye links khulne chahiye:
   - Privacy policy: `https://roommitara.github.io/roommitra-app/privacy.html`
   - Khata hatana: `https://roommitara.github.io/roommitra-app/delete-account.html`

Ye dono link Play Console mein daalne hain (step 4).

## 2. Upload key aur 4 GitHub secrets (ek baar ka kaam)

Play Store debug key se bana AAB nahi leta, isliye alag "upload key" chahiye.
Settings -> Secrets and variables -> Actions -> New repository secret mein ye 4 naam daalo:

| Secret ka naam | Kya daalna hai |
|---|---|
| `UPLOAD_KEYSTORE_B64` | upload keystore (.jks) file ka base64 text |
| `UPLOAD_STORE_PASSWORD` | keystore ka password |
| `UPLOAD_KEY_ALIAS` | key ka alias |
| `UPLOAD_KEY_PASSWORD` | key ka password |

Keystore banane ka kaam Claude se karwa sakte ho (aap bologe to wo bana ke dega).
Is key ki file aur passwords kisi safe jagah (Google Drive private folder + password manager) rakho.
Play App Signing mein ye sirf "upload key" hai: kho jaye to Play support se reset ho sakti hai.

Secrets daalne ke baad: Actions -> **Build AAB (Play Store)** -> Run workflow.
Banne ke baad Artifacts mein **RoomMitra-AAB** milega (zip ke andar `app-release.aab`).

Sirf build check karna ho (secrets ke bina): Run workflow mein **test_key** ON karo.
Us se jo file banti hai uska naam `RoomMitra-AAB-TESTKEY-DO-NOT-UPLOAD` hota hai. **Use Play Console mein kabhi upload mat karna.**

## 3. Play Console account

- Naye **personal** developer account ko production se pehle **closed test** chalana padta hai:
  **kam se kam 12 testers, lagatar 14 din opt-in**. ([Google ka page](https://support.google.com/googleplay/android-developer/answer/14151465))
- Isliye 12 aise log abhi se dhundho jinke paas Android phone aur Gmail ho.
- Package name `com.roommitra.roommitra_app` publish ke baad kabhi badal nahi sakta.

## 4. Play Console mein kya bharna hai

### App content
- **Privacy policy URL**: step 1 wala privacy.html link.
- **App access**: app mein login zaroori hai (sirf Google). Reviewer ko ek **test Google account** (email + password) dena padega. Is ke liye ek naya Gmail banao jisme 2-step verification band ho, warna reviewer login nahi kar payega.
- **Ads**: No (app mein koi ad nahi).
- **Target audience**: 18+ (policy mein bhi yahi likha hai). Children ke liye nahi.
- **Content rating**: questionnaire mein hinsa/gambling/etc. sab No. User-generated content: Yes (listing, photo).
- **Data deletion** (Data safety form ke andar): "Users can request deletion" = Yes, link = step 1 wala delete-account.html.

### Data safety form: jawab
Ye jawab code aur database dekh kar bane hain (23 Dec 2026). Form bharte waqt Play ke help text se ek baar milana.

| Play ka data type | Collected? | Required / Optional | Kyun (purpose) |
|---|---|---|---|
| Name | Yes | Required (Google login) | App functionality, Account management |
| Email address | Yes | Required (Google login) | App functionality, Account management |
| User IDs (account id) | Yes | Required | App functionality, Account management |
| Phone number | Yes | Optional (sirf room list karne wale ke liye zaroori) | App functionality |
| Address | Yes (room ka poora pata) | Optional (sirf room list karne wale ke liye) | App functionality |
| Photos | Yes (room ki aur profile ki photo) | Optional | App functionality |
| Precise location | Yes (owner jab GPS se ya map se pin lagata hai) | Optional | App functionality |
| Other user-generated content | Yes (listing text, report ki details) | Optional | App functionality |
| App interactions | Yes (pasandida, kaun si listing kholi, alerts) | Optional | App functionality |
| Device or other IDs | Yes (push notification token) | Optional | App functionality |

**Collected = No** rakho: Financial info, Health, Messages, Contacts, Calendar, Audio, Files, Web browsing, Search history, Crash logs, Diagnostics.
(Address search ka text sirf us waqt Google Places tak jaata hai, store nahi hota. Google ke hisaab se aisi "ephemeral" processing ko declare nahi karna padta. Ye hamari samajh hai, form ke help text se ek baar pakka kar lena.)

- **Shared with third parties**: No. Supabase (database/login/storage), Google (login, notification, address) hamari taraf se kaam karne wale service providers hain, Google ke hisaab se unko bhejna "sharing" nahi hai.
  Note: room ka owner naam aur phone login kiye hue users ko dikhta hai (Call/WhatsApp dabane par). Google ka page isko saaf nahi batata ki ye "sharing" gina jayega ya nahi. Ye hamara faisla hai aur policy mein ye khul kar likha hai.
- **Data encrypted in transit**: Yes (HTTPS).
- **Users can request data deletion**: Yes + link.
- **Independent security review**: No.
- **Play Families policy**: No.

### Store listing
- App naam, short description (80 akshar tak), full description (4000 tak): Hindi + English.
- App icon 512x512 PNG, feature graphic 1024x500, kam se kam 2 phone screenshots.
- Contact email: roommitara@gmail.com (policy mein bhi yahi hai).

## 5. Khata hatane ka request aaye to kya karein (roz ka runbook)

Request `roommitara@gmail.com` par aayegi (subject: *Delete my RoomMitra account*).

1. Dekho ki mail usi Google email se aayi hai jo app mein login hai. Alag email se aaye to pehle reply karke confirm karo.
2. Supabase dashboard -> project **room-mitara** -> Authentication -> Users -> us email ko dhundho -> **user ID copy karo** -> Delete user.
   Isse database ka sab kuch apne aap hat jaata hai: profile, listings, private phone/address, pasandida, alerts, notifications, device tokens, views, admin entry.
   Sirf `room_reports` ki rows rehti hain, par unme se uska naam hat jaata hai (reporter khali ho jaata hai).
3. Storage -> bucket **room-photos** -> us **user ID ke naam wala folder** kholo -> saari files select karke Delete. (Photos alag se hatani padti hain, apne aap nahi hatti.)
4. Us email par reply karo: "Aapka RoomMitra account aur data hata diya gaya hai."

## 6. Abhi ki kamiyaan (Play Store se pehle theek karni chahiye)

1. **App ke andar "Delete account" button nahi hai.** Play ka rule hai ki account banane wale app mein app ke andar delete karne ka raasta bhi ho, aur web link bhi. ([Google ka rule](https://support.google.com/googleplay/android-developer/answer/13327111)) Abhi sirf email wala raasta hai. Asli button banane ke liye ek naya server function aur app mein Profile mein button chahiye.
2. **App ke andar ki Terms mein purani baat likhi hai**: "mobile OTP verification may be used". OTP hat chuka hai. Andar ki privacy policy mein location, push token, alerts aur third-party sevaon ka zikr bhi nahi hai. Web wali policy sahi hai, andar wali ko usi ke hisaab se karna chahiye.
3. App ka launcher naam: build mein project name `roommitra_app` se banta hai. Phone pe dekho ki icon ke neeche kya naam dikhta hai. Agar `roommitra_app` dikhe to Play Store ke liye "RoomMitra" karna chahiye.
4. Target API level: Play naye apps par minimum target API level lagata hai. Build workflow ke log mein "Show SDK levels" step dikhayega ki Flutter kaun sa level use kar raha hai. Play Console upload par bhi check karega.
