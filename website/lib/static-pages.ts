import { isOrderingOpen } from "./storefront-policy";
import type { LocalizedCopy } from "@/components/StaticInfoPage";

const copy = (en: string, fa: string, ps: string): LocalizedCopy => ({
  en,
  "fa-AF": fa,
  "ps-AF": ps
});

const open = isOrderingOpen();
const catalogue = { href: "/shop", label: copy("Browse products", "دیدن محصولات", "توکي وګورئ") };
const history = { href: "/account/orders", label: copy("My orders", "سفارش‌های من", "زما فرمایشونه") };
const support = { href: "/account/support", label: copy("Support conversations", "گفت‌وگوهای پشتیبانی", "د ملاتړ خبرې اترې") };
const prescriptionPrivacy = copy(
  "Only you and authorized pharmacy staff can view your prescription files.",
  "فقط شما و کارمندان مجاز داروخانه به فایل‌های نسخهٔ شما دسترسی دارید.",
  "یوازې تاسو او د درملتون مجاز کارکوونکي ستاسو د نسخې فایلونه لیدلی شئ."
);

export const staticPages = {
  about: {
    eyebrow: copy("About us", "درباره ما", "زموږ په اړه"),
    title: copy("Care, within reach", "مراقبت، در دسترس شما", "پاملرنه، ستاسو په لاس کې"),
    intro: copy(
      "Find medicines by name and compare the strength, dosage form and pack size of each product.",
      "دوا را به نام آن جستجو کنید و مقدار، شکل دوا و اندازهٔ بسته‌ها را با هم مقایسه کنید.",
      "درمل په نوم ولټوئ او د هر توکي قوت، د درملو بڼه او د بستې اندازه پرتله کړئ."
    ),
    sections: [
      {
        title: copy("Your account", "حساب شما", "ستاسو حساب"),
        body: copy(
          "Save products to your favorites. Sign in to see your order history, prescriptions and messages.",
          "محصولات را به فهرست علاقه‌مندی‌ها بیفزایید. برای دیدن سفارش‌های پیشین، نسخه‌ها و پیام‌ها وارد حساب خود شوید.",
          "توکي د خوښې په لړ کې وساتئ. د پخوانیو فرمایشونو، نسخو او پیغامونو د لیدلو لپاره خپل حساب ته ننوځئ."
        )
      }
    ],
    action: catalogue
  },
  contact: {
    eyebrow: copy("Contact", "تماس", "اړیکه"),
    title: copy("How can we help?", "چگونه می‌توانیم کمک کنیم؟", "څنګه مرسته درسره وکړو؟"),
    intro: copy(
      "Sign in to read replies from the pharmacy. You can also find order and prescription updates in your notifications.",
      "برای خواندن پاسخ‌های داروخانه وارد حساب خود شوید. خبرهای مربوط به سفارش و نسخه را نیز در بخش اعلان‌ها ببینید.",
      "د درملتون د ځوابونو لوستلو لپاره خپل حساب ته ننوځئ. د فرمایش او نسخې په اړه تازه معلومات هم په خبرتیاوو کې وګورئ."
    ),
    sections: [
      {
        title: copy("Urgent care", "حالت عاجل", "بیړنۍ پاملرنه"),
        body: copy(
          "Darmalton is not an emergency service. Contact local emergency health services for urgent medical help.",
          "درملتون خدمات عاجل نیست. برای کمک فوری طبی با خدمات صحی اضطراری محل تماس بگیرید.",
          "درملتون بیړنی خدمت نه دی. د عاجلې طبي مرستې لپاره له سیمه‌ییزو بیړنیو روغتیايي خدمتونو سره اړیکه ونیسئ."
        )
      }
    ],
    action: support
  },
  help: {
    eyebrow: copy("Help", "راهنما", "لارښود"),
    title: copy("Customer help", "راهنمای مشتری", "د پېرودونکي لارښود"),
    intro: open ? copy(
      "Find products, upload a prescription, manage your cart and follow your orders from one account.",
      "محصول را پیدا کنید، نسخه بفرستید، سبد را مدیریت کنید و سفارش را از یک حساب پیگیری کنید.",
      "توکي ومومئ، نسخه پورته کړئ، ټوکرۍ اداره کړئ او خپل فرمایشونه له یوه حسابه تعقیب کړئ."
    ) : copy(
      "You can browse products and save favorites. New orders and prescription uploads are currently unavailable.",
      "محصولات را ببینید و به علاقه‌مندی‌ها بیفزایید. ثبت سفارش و ارسال نسخهٔ جدید فعلاً ممکن نیست.",
      "توکي وګورئ او د خوښې په لړ کې یې وساتئ. اوس نوی فرمایش نه شئ ثبتولای او نسخه نه شئ پورته کولای."
    ),
    sections: open ? [
      {
        title: copy("Ordering", "سفارش", "فرمایش"),
        body: copy(
          "Add an available non-prescription product to your cart, sign in, select an address and confirm cash on delivery.",
          "محصول موجود بدون نسخه را به سبد بیفزایید، وارد شوید، آدرس را انتخاب و پرداخت هنگام تحویل را تأیید کنید.",
          "موجود بې نسخې توکی ټوکرۍ ته واچوئ، ننوځئ، پته وټاکئ او د سپارلو پر مهال نغدې پیسې تایید کړئ."
        )
      },
      {
        title: copy("Prescriptions", "نسخه‌ها", "نسخې"),
        body: copy(
          "Prescription products enter the cart only after an authorized review and approval.",
          "داروی نسخه‌ای فقط پس از بررسی و تأیید مجاز وارد سبد می‌شود.",
          "نسخه‌يي درمل یوازې له مجازې ارزونې او تایید وروسته ټوکرۍ ته داخلېږي."
        )
      }
    ] : [
      {
        title: copy("Find a product", "جستجوی محصول", "توکی ولټوئ"),
        body: copy(
          "Search by brand or generic name. Open a product to check its strength, form and pack size.",
          "نام تجارتی یا جنریک دوا را جستجو کنید. برای بررسی مقدار، شکل دوا و اندازهٔ بسته، صفحهٔ محصول را باز کنید.",
          "د درملو سوداګریز یا جنریک نوم ولټوئ. د قوت، بڼې او د بستې د اندازې کتلو لپاره د توکي پاڼه پرانیزئ."
        )
      },
      {
        title: copy("Save a pack", "ذخیرهٔ بسته", "بسته وساتئ"),
        body: copy(
          "Select the heart beside the pack. Open Favorites to find it again.",
          "علامت قلب کنار بسته را انتخاب کنید. برای دیدن دوبارهٔ آن به علاقه‌مندی‌ها بروید.",
          "د بستې تر څنګ د زړه نښه وټاکئ. د بیا لیدلو لپاره یې د خوښې لړ پرانیزئ."
        )
      },
      {
        title: copy("Check your records", "دیدن سوابق", "خپله مخینه وګورئ"),
        body: copy(
          "Sign in to see previous orders, prescriptions and support conversations in your account.",
          "برای دیدن سفارش‌های قبلی، نسخه‌ها و گفت‌وگوهای پشتیبانی وارد حساب خود شوید.",
          "د پخوانیو فرمایشونو، نسخو او د ملاتړ د خبرو اترو لیدلو لپاره خپل حساب ته ننوځئ."
        )
      }
    ],
    action: catalogue
  },
  faq: {
    eyebrow: copy("FAQ", "پرسش‌های متداول", "ډېرې پوښتل شوې پوښتنې"),
    title: copy("Frequently asked questions", "پرسش‌های متداول", "ډېرې پوښتل شوې پوښتنې"),
    intro: copy(
      "Answers about browsing, prescriptions, stock and ordering.",
      "پاسخ‌هایی درباره مشاهده محصولات، نسخه، موجودی و سفارش.",
      "د توکو کتنې، نسخې، موجودۍ او فرمایش په اړه ځوابونه."
    ),
    sections: [
      {
        title: copy("Can I browse without an account?", "آیا بدون حساب می‌توانم محصولات را ببینم؟", "ایا له حساب پرته توکي کتلی شم؟"),
        body: copy(
          "Yes. You only need to sign in to access your private records.",
          "بله. برای دسترسی به سوابق خصوصی خود باید وارد حساب شوید.",
          "هو. خپلو شخصي اسنادو ته د لاسرسي لپاره خپل حساب ته ننوځئ."
        )
      },
      {
        title: copy("Can I place an order?", "آیا می‌توانم سفارش بدهم؟", "ایا فرمایش ثبتولای شم؟"),
        body: open ? copy(
          "Sign in to check out. Prices and stock are checked again before the order is confirmed.",
          "برای ثبت سفارش وارد حساب خود شوید. قیمت و موجودی پیش از تأیید سفارش دوباره بررسی می‌شود.",
          "د فرمایش ثبتولو لپاره خپل حساب ته ننوځئ. بیه او موجودي د فرمایش تر تایید مخکې بیا کتل کېږي."
        ) : copy(
          "New orders are currently unavailable. A catalogue listing alone does not confirm stock or price.",
          "ثبت سفارش جدید فعلاً ممکن نیست. نمایش محصول در فهرست به معنی تأیید موجودی یا قیمت آن نیست.",
          "اوس نوی فرمایش نه شئ ثبتولای. په لړ کې د توکي ښکارېدل یې بیه یا موجودي نه تاییدوي."
        )
      },
      {
        title: copy("Who can see my prescriptions?", "چه کسی نسخه‌هایم را می‌بیند؟", "څوک زما نسخې لیدلی شي؟"),
        body: prescriptionPrivacy
      }
    ],
    action: { href: "/help", label: copy("Customer help", "راهنمای مشتری", "د پېرودونکي لارښود") }
  },
  prescriptionHelp: {
    eyebrow: copy("Prescription help", "راهنمای نسخه", "د نسخې لارښود"),
    title: open ? copy("How prescription upload works", "راهنمای ارسال نسخه", "د نسخې پورته کولو لارښود")
      : copy("Your prescriptions", "نسخه‌های شما", "ستاسو نسخې"),
    intro: open ? copy(
      "Send a clear JPG, PNG or PDF. Your file stays private to you and authorized pharmacy staff.",
      "عکس یا PDF واضح بفرستید. فایل فقط برای شما و کارمندان مجاز قابل دسترسی است.",
      "روښانه JPG، PNG یا PDF واستوئ. فایل یوازې تاسو او مجاز درملتون کارکوونکي لیدلی شي."
    ) : copy(
      "New prescription uploads are currently unavailable. Sign in to check the status of an existing prescription.",
      "ارسال نسخهٔ جدید فعلاً ممکن نیست. برای دیدن وضعیت نسخه‌های قبلی وارد حساب خود شوید.",
      "اوس نوې نسخه نه شئ پورته کولای. د پخوانۍ نسخې د حالت لیدلو لپاره خپل حساب ته ننوځئ."
    ),
    sections: open ? [
      {
        title: copy("Review", "بررسی", "ارزونه"),
        body: copy("The pharmacy may approve, reject or request clarification. Upload does not create an order.", "داروخانه می‌تواند نسخه را تأیید یا رد کند یا توضیح بخواهد. ارسال نسخه سفارش ایجاد نمی‌کند.", "درملتون نسخه تایید یا ردولی شي، یا وضاحت غوښتلی شي. پورته کول فرمایش نه جوړوي.")
      }
    ] : [
      { title: copy("Privacy", "حریم خصوصی", "محرمیت"), body: prescriptionPrivacy }
    ],
    action: open ? {
      href: "/prescriptions/upload",
      label: copy("Upload prescription", "ارسال نسخه", "نسخه پورته کړئ")
    } : { href: "/account/prescriptions", label: copy("My prescriptions", "نسخه‌های من", "زما نسخې") }
  },
  delivery: {
    eyebrow: copy("Delivery", "تحویل", "سپارل"),
    title: copy("Delivery and ordering", "تحویل و سفارش", "سپارل او فرمایش"),
    intro: open ? copy(
      "Check delivery availability and fees at checkout before confirming your order.",
      "پیش از تأیید سفارش، امکان تحویل و هزینهٔ آن را بررسی کنید.",
      "د فرمایش تر تایید مخکې د سپارلو امکان او لګښت وګورئ."
    ) : copy(
      "We are not accepting new delivery orders at the moment.",
      "در حال حاضر سفارش جدید برای تحویل پذیرفته نمی‌شود.",
      "اوس د سپارلو لپاره نوي فرمایشونه نه منل کېږي."
    ),
    sections: [
      {
        title: copy("Track an order", "پیگیری سفارش", "فرمایش وڅارئ"),
        body: copy(
          "Sign in and select an order from your history to see its latest status.",
          "وارد حساب شوید و از فهرست سفارش‌ها، سفارش مورد نظر را برای دیدن آخرین وضعیت آن انتخاب کنید.",
          "خپل حساب ته ننوځئ او د فرمایشونو له لړ څخه خپل فرمایش وټاکئ چې وروستی حالت یې وګورئ."
        )
      }
    ],
    action: history
  },
  returns: {
    eyebrow: copy("Returns", "بازگشت و لغو", "بېرته ستنول او لغوه کول"),
    title: copy("Returns and cancellation", "بازگشت و لغو سفارش", "بېرته ستنول او د فرمایش لغوه کول"),
    intro: copy(
      "Open the order in your account to check its status and available cancellation options.",
      "برای بررسی وضعیت سفارش و امکان لغو آن، سفارش را در حساب خود باز کنید.",
      "د فرمایش د حالت او د لغوه کولو د امکان کتلو لپاره په خپل حساب کې فرمایش پرانیزئ."
    ),
    sections: [
      {
        title: copy("Returns", "بازگشت کالا", "د توکو بېرته ستنول"),
        body: copy(
          "Keep the product and its packaging unchanged. Review the pharmacy’s instructions before returning any item.",
          "محصول و بسته‌بندی آن را بدون تغییر نگه دارید. پیش از بازگرداندن کالا، راهنمایی داروخانه را بررسی کنید.",
          "توکی او بسته بندي یې مه بدلوئ. د هر توکي له بېرته ستنولو مخکې د درملتون لارښوونې وګورئ."
        )
      }
    ],
    action: history
  },
  privacy: {
    eyebrow: copy("Privacy", "حریم خصوصی", "محرمیت"),
    title: copy("Your information is handled carefully", "اطلاعات شما با احتیاط نگهداری می‌شود", "ستاسو معلومات په پاملرنې ساتل کېږي"),
    intro: copy("Account, address and prescription data is used to provide and protect the service.", "اطلاعات حساب، آدرس و نسخه برای ارائه و حفاظت از خدمات استفاده می‌شود.", "د حساب، پتې او نسخې معلومات د خدمت د وړاندې کولو او خوندي کولو لپاره کارېږي."),
    sections: [
      {
        title: copy("Private records", "سوابق خصوصی", "شخصي سوابق"),
        body: prescriptionPrivacy
      }
    ]
  },
  terms: {
    eyebrow: copy("Terms", "شرایط استفاده", "د کارولو شرایط"),
    title: copy("Responsible use of Darmalton", "استفاده مسئولانه از درملتون", "د درملتون مسؤلانه کارول"),
    intro: copy("Provide accurate information and do not treat product content as a medical diagnosis.", "اطلاعات درست ارائه کنید و معلومات محصول را جای تشخیص طبی ندانید.", "سم معلومات ورکړئ او د توکو معلومات طبي تشخیص مه ګڼئ."),
    sections: [
      {
        title: copy("Price and stock", "قیمت و موجودی", "بیه او موجودي"),
        body: copy(
          "A product listing does not guarantee stock or a selling price. Prescription medicines require an authorized review.",
          "نمایش محصول در فهرست، موجودی یا قیمت فروش را تضمین نمی‌کند. دواهای نسخه‌ای نیاز به بررسی افراد مجاز دارند.",
          "په لړ کې د توکي ښکارېدل یې موجودي یا د پلور بیه نه تضمینوي. نسخه‌يي درمل د مجازو کسانو ارزونې ته اړتیا لري."
        )
      }
    ]
  },
  app: {
    eyebrow: copy("Mobile app", "اپلیکیشن موبایل", "موبایل اپ"),
    title: copy("Darmalton", "درملتون", "درملتون"),
    intro: copy("See the mobile app and platform availability.", "با اپلیکیشن درملتون آشنا شوید.", "د درملتون له اپ سره آشنا شئ."),
    sections: [],
    action: { href: "/app", label: copy("View app", "دیدن اپلیکیشن", "اپ وګورئ") }
  },
  reset: {
    eyebrow: copy("Account help", "راهنمای حساب", "د حساب مرسته"),
    title: copy("Reset password", "بازنشانی رمز عبور", "پټنوم بدلول"),
    intro: copy(
      "Open the recovery link sent to your email. If it has expired, request a new one.",
      "لینک بازیابی فرستاده‌شده به ایمیل خود را باز کنید. اگر اعتبار آن تمام شده است، لینک جدید بخواهید.",
      "خپل برېښنالیک ته د پټنوم د بېرته ترلاسه کولو لېږل شوی لینک پرانیزئ. که وخت یې تېر شوی وي، نوی لینک وغواړئ."
    ),
    sections: [
      {
        title: copy("Protect your account", "حفاظت از حساب", "خپل حساب خوندي کړئ"),
        body: copy("Do not share passwords or recovery links. Ask the pharmacy team for account help.", "رمز یا لینک بازیابی را با دیگران شریک نکنید. از تیم داروخانه کمک بخواهید.", "پټنوم یا د بېرته اخیستلو لینک له نورو سره مه شریکوئ. د درملتون له ډلې مرسته وغواړئ.")
      }
    ],
    action: { href: "/forgot-password", label: copy("Request a new link", "درخواست لینک جدید", "نوی لینک وغواړئ") }
  }
} as const;
