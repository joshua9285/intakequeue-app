"""All IntakeQueue flowchart figures. Edit text here, then run build_flowchart.py."""
from fcengine import Fig

FIGS = []


def fig(*a, **k):
    f = Fig(*a, **k)
    FIGS.append(f)
    return f


# Off-page connector letters: letter -> (meaning, figure key that receives it)
CONNECTORS = {
    "B": ("Patient dashboard", "book"),
    "C": ("Patient arrives at the RHU", "checkin"),
    "D": ("Station queue", "station"),
    "E": ("Manage appointment", "manage"),
    "F": ("Queue status, profile, log out", "status"),
    "G": ("Front desk", "checkin"),
    "J": ("Service at the station", "service"),
    "K": ("Visit and queue number", "queue"),
    "M": ("Admin settings", "admin"),
    "P": ("Predictive analytics", "predict"),
    "Q": ("Public queue display", "display"),
    "R": ("Reports and barangay map", "reports"),
    "S": ("Staff site login", "staff"),
    "W": ("Walk-in registration", "walkin"),
    "H": ("Profile and family members", "fam"),
    "N": ("More admin tasks", "admin2"),
}

# ---------------------------------------------------------------- overview
f = fig("ov", "System overview: one visit from start to finish",
        "The big picture. Every box names the figure that shows it in detail. "
        "Solid arrows are the patient's path; dashed arrows are data going to and "
        "from the centralized database.", cw=240, loose=True)
f.n("s", 0.5, 0, "start", "Start", code=False)
f.n("acct", 0, 1, "proc", "Patient site: register\nwith consent, log in\n(Fig. {@acct})", "pat")
f.n("book", 0, 2, "proc", "Book, reschedule or\ncancel appointment\n(Fig. {@book}, {@manage})", "pat")
f.n("arr", 0, 3, "man", "Arrives on the\nappointment date", "pat")
f.n("walk", 1, 3, "man", "Walk-in patient\narrives (no booking)", "pat")
f.n("desk", 0.5, 4, "proc", "Front desk: appointment check-in\nor walk-in registration\n(Fig. {@checkin}, {@walkin})", "desk", w=250)
f.n("qn", 0.5, 5, "proc", "Visit created, one queue number\nfor the whole visit (Fig. {@queue})", "sys", w=250)
f.n("st1", 0.5, 6, "proc", "Station 1: Vital Signs\n(call, serve, transfer: Fig. {@station}, {@service})", "hw", w=250)
f.n("st2", 0.5, 7, "proc", "Station 2: PhilHealth verification,\nhealth assessment, photo consent", "hw", w=250)
f.n("st3", 0.5, 8, "proc", "Station 3: Consultation\n(diagnosis category recorded)", "hw", w=250)
f.n("st4", 0.5, 9, "proc", "Station 4: Pharmacy\n(if medicine is prescribed)", "hw", w=250)
f.n("done", 0.5, 10, "end", "Visit completed", code=False)
f.n("dbx", 2.15, 6.5, "db", "Centralized\ndatabase\n(Supabase, Row\nLevel Security)", "sys", w=150, code=False)
f.n("disp", 3.3, 3, "disp", "Public queue display:\nnumbers only (Fig. {@display})", "sys")
f.n("pd", 3.3, 4, "disp", "Patient dashboard:\nlive queue status (Fig. {@status})", "sys")
f.n("rep", 3.3, 5, "disp", "Staff dashboard: volume,\nwaiting time (Fig. {@reports})", "staff")
f.n("map", 3.3, 6, "disp", "Barangay health service\nmap (Fig. {@reports})", "staff")
f.n("pred", 3.3, 7, "disp", "Possible disease trend,\nsimulated data (Fig. {@predict})", "staff")
f.n("adm", 3.3, 8, "proc", "Admin: accounts, services,\nschedules, rules (Fig. {@admin})", "adm")
f.n("ev", 3.3, 10, "proc", "Pilot test and evaluation\n(Fig. {@research})", "res")
f.e("s", "acct", s="B", t="T", pts=[(None, 0.5), (0, None)])
f.e("s", "walk", s="B", t="T", pts=[(None, 0.5), (1, None)])
f.e("acct", "book")
f.e("book", "arr")
f.e("arr", "desk", s="B", t="T")
f.e("walk", "desk", s="B", t="T")
f.e("desk", "qn")
f.e("qn", "st1")
f.e("st1", "st2")
f.e("st2", "st3")
f.e("st3", "st4")
f.e("st4", "done")
f.e("qn", "dbx", s="R", t="L", dashed=True, lane=1.62)
f.e("st3", "dbx", s="R", t="L", dashed=True, lane=1.62)
f.e("dbx", "disp", s="R", t="L", dashed=True, lane=2.8)
f.e("dbx", "pd", s="R", t="L", dashed=True, lane=2.8)
f.e("dbx", "rep", s="R", t="L", dashed=True, lane=2.8)
f.e("dbx", "map", s="R", t="L", dashed=True, lane=2.8)
f.e("dbx", "pred", s="R", t="L", dashed=True, lane=2.8)
f.e("adm", "dbx", s="L", t="R", dashed=True, lane=2.8)

# ------------------------------------------------------- patient account
f = fig("acct", "Entering the system and the patient account",
        "Who is using IntakeQueue, patient registration with the Data Privacy Act "
        "consent notice, and patient login.")
f.n("s", 1, 0, "start", "Start", code=False)
f.n("open", 1, 1, "proc", "Open IntakeQueue in a\nweb browser (phone\nor computer)", "pat",
    d="The user opens the web application. It is a web app only; nothing is installed.")
f.n("land", 1, 2, "proc", "Show landing page", "sys",
    d="The landing page offers three entries: patient site, staff site, and the public queue display.")
f.n("who", 1, 3, "dec", "Who is using\nthe site?", "pat",
    d="The user picks the entry that applies. Staff and the display screen leave this figure through connectors S and Q.")
f.n("Q", 0, 3, "opout", "Q", cap="Public queue\ndisplay, Fig. {@display}", cap_side="l")
f.n("S", 2, 3, "opout", "S", cap="Staff site,\nFig. {@staff}")
f.n("has", 1, 4, "dec", "Already has a\npatient account?", "pat",
    d="A returning patient logs in; a new patient registers first.")
f.n("c1in", 0, 5, "conn", "1")
f.n("login", 1, 5, "io", "Enter email\nand password", "pat",
    d="The patient enters the email and password chosen at registration.")
f.n("ok", 1, 6, "dec", "Login\nsuccessful?", "sys",
    d="The system checks the credentials through Supabase Auth.")
f.n("err", 0, 6, "proc", "Show error; retry, or\nreset password through\nan emailed link", "sys",
    d="Wrong credentials show an error. A forgotten password is reset through an emailed link (SMS is out of scope).")
f.n("sess", 1, 7, "proc", "Open patient session\n(own records only)", "sys",
    d="Row Level Security lets the patient see only their own profile, appointments and queue entries.")
f.n("B", 1, 8, "opout", "B", cap="Patient dashboard,\nFig. {@book}")
f.n("cons", 2, 4, "proc", "Show Data Privacy\nconsent notice\n(RA 10173)", "sys",
    d="Before any data is entered, the notice explains what is collected, why, who can see it, and how long it is kept.")
f.n("agree", 2, 5, "dec", "Patient agrees?", "pat",
    d="Registration continues only with consent.")
f.n("stop", 3, 5, "proc", "Stop registration;\nno data saved", "sys",
    d="If the patient declines, nothing is stored. The patient can still be served as a walk-in at the RHU.")
f.n("end1", 4, 5, "end", "End", code=False)
f.n("info", 2, 6, "io", "Enter basic info: name,\nbirthdate, sex, barangay,\ncontact no., email,\npassword", "pat",
    d="Basic information only. Barangay is chosen from the 23 barangays of Luisiana or 'Outside Luisiana'. No medical history is asked on the patient site.")
f.n("minor", 2, 7, "dec", "Below 18 years\nold?", "sys",
    d="Age is computed from the birthdate.")
f.n("guard", 3, 7, "io", "Enter parent or\nguardian name and\ncontact no.", "pat",
    d="Required for minors. A parent or guardian may register on the minor's behalf.")
f.n("valid", 2, 8, "dec", "Required fields\ncomplete and\nvalid?", "sys",
    d="Checks required fields, date format, birthdate not in the future, valid contact number and email, password rules.")
f.n("fix", 3, 8, "proc", "Highlight errors;\npatient corrects\nthem", "sys",
    d="Errors are shown beside each field; the patient corrects and resubmits.")
f.n("dupacc", 2, 9, "dec", "Email already\nused by an\naccount?", "sys",
    d="Only the login email must be unique. A shared contact number is allowed, because families often share one phone; other family members are added under one account (Fig. {@fam}).")
f.n("exists", 3, 9, "proc", "Tell patient an\naccount exists; log\nin instead", "sys",
    d="The patient is sent to login (and password reset if needed).")
f.n("c1a", 4, 9, "conn", "1")
f.n("dup", 2, 10, "dec", "Possible duplicate\n(same name and\nbirthdate)?", "sys",
    d="Looks for an existing patient record, for example one made earlier by front-desk staff.")
f.n("flag", 3, 10, "proc", "Keep record; flag for\nadmin duplicate review\n(no automatic merge)", "sys",
    d="Merging two different people by mistake is worse than keeping a duplicate, so the admin reviews it (Fig. {@admin}).")
f.n("save", 2, 11, "proc", "Create account and\npatient profile with\npermanent patient ID", "sys", db=True,
    d="The account, the consent record and the profile are saved. The permanent patient ID never uses the name.")
f.n("c1b", 2, 12, "conn", "1")
f.e("s", "open")
f.e("open", "land")
f.e("land", "who")
f.e("who", "Q", "Queue display", s="L", t="R")
f.e("who", "S", "Staff", s="R", t="L")
f.e("who", "has", "Patient")
f.e("has", "login", "Yes")
f.e("has", "cons", "No", s="R", t="L")
f.e("c1in", "login", s="R", t="L")
f.e("login", "ok")
f.e("ok", "err", "No", s="L", t="R")
f.e("err", "c1in", s="T", t="B")
f.e("ok", "sess", "Yes")
f.e("sess", "B")
f.e("cons", "agree")
f.e("agree", "stop", "No", s="R", t="L")
f.e("stop", "end1")
f.e("agree", "info", "Yes")
f.e("info", "minor")
f.e("minor", "guard", "Yes", s="R", t="L")
f.e("guard", "valid", s="B", t="T")
f.e("minor", "valid", "No")
f.e("valid", "fix", "No", s="R", t="L")
f.e("fix", "info", s="R", t="R", lane=3.55)
f.e("valid", "dupacc", "Yes")
f.e("dupacc", "exists", "Yes", s="R", t="L")
f.e("exists", "c1a")
f.e("dupacc", "dup", "No")
f.e("dup", "flag", "Yes", s="R", t="L")
f.e("flag", "save", s="B", t="T")
f.e("dup", "save", "No")
f.e("save", "c1b")

# ------------------------------------------------------- booking
f = fig("book", "Patient dashboard and online appointment booking",
        "How a patient books an available slot. Every check that can stop a booking is shown, "
        "including the final capacity check that prevents two patients from taking the last slot.")
f.n("B", 0, 0, "opin", "B")
f.n("dash", 0, 1, "proc", "Show patient dashboard:\nappointments, queue\nstatus, profile", "sys",
    d="The home screen of the patient site. It also shows notices such as 'Please reschedule' when the RHU changed a schedule.")
f.n("c2in", 1, 1, "conn", "2")
f.n("bk", 0, 2, "dec", "Book a new\nappointment?", "pat",
    d="Other dashboard actions continue in Fig. {@manage} and Fig. {@status} through connector E.")
f.n("E", 1, 2, "opout", "E", cap="Other dashboard\nactions, Fig. {@manage}")
f.n("who", 0, 3, "io", "Select patient: self\nor a family member", "pat",
    d="An account holder can book for family members registered under the account (Fig. {@fam}).")
f.n("svc", 0, 4, "io", "Select health service\n(e.g., consultation,\nprenatal, immunization)", "pat",
    d="The list of services comes from the configuration set by the admin (placeholder until the RHU confirms it).")
f.n("svcok", 0, 5, "dec", "Service open\nfor online booking\non that day?", "sys",
    d="A service may run only on certain days (for example the adolescent clinic) or be suspended.")
f.n("svcno", 1, 5, "proc", "Show service\nschedule or 'not\navailable' notice", "sys",
    d="The patient sees when the service runs and picks again.")
f.n("slot", 0, 6, "io", "Select date and\ntime slot", "pat",
    d="Only dates inside the booking window and RHU working days are offered.")
f.n("slotok", 0, 7, "dec", "Slot valid?\n(future date, RHU\nopen, slots left)", "sys",
    d="Rejects past dates, closed days and holidays, and full slots.")
f.n("slotno", 1, 7, "proc", "Show 'full' or\n'closed'; pick\nanother slot", "sys",
    d="The patient chooses another date or time.")
f.n("dbl", 0, 8, "dec", "Already booked for\nthis service and\ndate?", "sys",
    d="One active booking per service per day; prevents double booking.")
f.n("dblno", 1, 8, "proc", "Show existing\nbooking; no double\nbooking", "sys",
    d="The patient is shown the booking they already have.")
f.n("c2a", 2, 8, "conn", "2")
f.n("sum", 0, 9, "proc", "Show summary: service,\ndate, time, reminders", "sys",
    d="Reminders include bringing the reference number and arriving before the no-show cutoff.")
f.n("conf", 0, 10, "dec", "Patient\nconfirms?", "pat",
    d="The patient can still back out; nothing is saved yet.")
f.n("c2b", 1, 10, "conn", "2")
f.n("final", 0, 11, "dec", "Final check at save:\nslot still free?", "sys",
    d="Done inside one database transaction, so two patients cannot take the last slot at the same moment (no overbooking).")
f.n("taken", 1, 11, "proc", "Slot was just taken;\npick another time", "sys",
    d="Another patient booked it first; the patient picks again.")
f.n("save", 0, 12, "proc", "Save appointment\n(Booked) and create\nreference number", "sys", db=True,
    d="Status Booked. The reference number is used at the front desk.")
f.n("show", 0, 13, "proc", "Show confirmation with\nreference no.; listed\non dashboard", "sys",
    d="No SMS or email reminder is sent (SMS is out of scope); the booking stays visible on the dashboard.")
f.n("go", 0, 14, "man", "Patient goes to the\nRHU on the date", "pat",
    d="If the patient does not check in before the no-show cutoff, the system marks the booking No-show (Fig. {@display}).")
f.n("C", 0, 15, "opout", "C", cap="Front desk,\nFig. {@checkin}")
f.e("B", "dash")
f.e("c2in", "dash", s="L", t="R")
f.e("dash", "bk")
f.e("bk", "E", "No", s="R", t="L")
f.e("bk", "who", "Yes")
f.e("who", "svc")
f.e("svc", "svcok")
f.e("svcok", "svcno", "No", s="R", t="L")
f.e("svcno", "svc", s="T", t="R")
f.e("svcok", "slot", "Yes")
f.e("slot", "slotok")
f.e("slotok", "slotno", "No", s="R", t="L")
f.e("slotno", "slot", s="T", t="R")
f.e("slotok", "dbl", "Yes")
f.e("dbl", "dblno", "Yes", s="R", t="L")
f.e("dblno", "c2a")
f.e("dbl", "sum", "No")
f.e("sum", "conf")
f.e("conf", "c2b", "No", s="R", t="L")
f.e("conf", "final", "Yes")
f.e("final", "taken", "No", s="R", t="L")
f.e("taken", "slot", s="R", t="R", lane=1.6)
f.e("final", "save", "Yes")
f.e("save", "show")
f.e("show", "go")
f.e("go", "C")

# ------------------------------------------------------- manage appointment
f = fig("manage", "Patient: reschedule or cancel an appointment",
        "Only upcoming (Booked) appointments can be changed. Rescheduling keeps the same reference "
        "number and releases the old slot; cancelling releases the slot.")
f.n("E", 0, 0, "opin", "E")
f.n("man", 0, 1, "dec", "Manage an\nappointment?", "pat",
    d="Otherwise the patient goes on to queue status, profile or log out (Fig. {@status}).")
f.n("F", 1, 1, "opout", "F", cap="Queue status, profile,\nlog out, Fig. {@status}")
f.n("list", 0, 2, "proc", "List appointments with\nstatus (Booked, Checked-in,\nCompleted, Cancelled,\nNo-show)", "sys",
    d="Bookings hit by an RHU schedule change are flagged 'Please reschedule'.")
f.n("up", 0, 3, "dec", "Selected one still\nupcoming (Booked)?", "sys",
    d="Past or closed appointments are read-only.")
f.n("ro", 1, 3, "proc", "View only; closed\nappointments cannot\nbe changed", "sys",
    d="Shows the details of the past appointment.")
f.n("B1", 2, 3, "opout", "B", cap="Dashboard,\nFig. {@book}")
f.n("rc", 0, 4, "dec", "Reschedule or\ncancel?", "pat",
    d="The patient chooses what to do with the booking.")
f.n("new", 0, 5, "io", "Select new date\nand time slot", "pat",
    d="Same rules as booking: future date, RHU open, inside the booking window.")
f.n("newok", 0, 6, "dec", "New slot valid and\nstill free?", "sys",
    d="Checked in one transaction to avoid overbooking.")
f.n("newno", 1, 6, "proc", "Show slot\nunavailable; pick\nanother", "sys",
    d="The patient picks a different slot.")
f.n("move", 0, 7, "proc", "Move booking to new\nslot; release old slot;\nkeep reference no.", "sys", db=True,
    d="The old slot becomes available to other patients right away.")
f.n("B2", 0, 8, "opout", "B", cap="Dashboard, Fig. {@book}")
f.n("cc", 2, 4, "dec", "Confirm\ncancellation?", "pat",
    d="Asked once so a cancel is never accidental.")
f.n("B3", 3, 4, "opout", "B", cap="Dashboard,\nFig. {@book}")
f.n("cx", 2, 5, "proc", "Set status Cancelled;\nrelease the slot", "sys", db=True,
    d="The patient may book again at any time.")
f.n("B4", 2, 6, "opout", "B", cap="Dashboard, Fig. {@book}")
f.e("E", "man")
f.e("man", "F", "No", s="R", t="L")
f.e("man", "list", "Yes")
f.e("list", "up")
f.e("up", "ro", "No", s="R", t="L")
f.e("ro", "B1")
f.e("up", "rc", "Yes")
f.e("rc", "new", "Reschedule")
f.e("rc", "cc", "Cancel", s="R", t="L")
f.e("new", "newok")
f.e("newok", "newno", "No", s="R", t="L")
f.e("newno", "new", s="T", t="R")
f.e("newok", "move", "Yes")
f.e("move", "B2")
f.e("cc", "B3", "No", s="R", t="L")
f.e("cc", "cx", "Yes")
f.e("cx", "B4")

# ------------------------------------------------------- queue status / profile
f = fig("status", "Patient: live queue status and log out",
        "What the patient sees on their own phone during the visit, without names being called out. "
        "Updates arrive in real time; no SMS is sent.")
f.n("F", 0, 0, "opin", "F")
f.n("vq", 0, 1, "dec", "View queue\nstatus?", "pat",
    d="Opens the live queue card of today's visit (for the patient or a family member).")
f.n("ep", 2, 1, "dec", "Edit profile or\nfamily members?", "pat",
    d="Basic information only; clinical information cannot be edited by patients.")
f.n("H", 2, 2, "opout", "H", cap="Profile and family\nmembers, Fig. {@fam}")
f.n("lo", 3, 1, "proc", "Log out; session\nends", "pat",
    d="Ends the session on this device.")
f.n("end", 3, 2, "end", "End", code=False)
f.n("ci", 0, 2, "dec", "Checked in today\n(active visit)?", "sys",
    d="A queue number exists only after check-in at the front desk.")
f.n("nci", 1, 2, "proc", "Show appointment and\n'present reference no.\nat the front desk'", "sys",
    d="Before check-in there is no queue number yet.")
f.n("B1", 1, 3, "opout", "B", cap="Dashboard,\nFig. {@book}")
f.n("card", 0, 3, "proc", "Show queue no., current\nstation, patients ahead\nand status (live)", "sys",
    d="Status is one of Waiting, Called, In service, Skipped, Completed for the current station step.")
f.n("called", 0, 4, "dec", "Status is\nCalled?", "sys",
    d="Called means the station has called this queue number.")
f.n("calla", 1, 4, "proc", "Alert: 'Now serving,\nproceed to [station]'", "sys",
    d="Shown on the patient's screen together with the public display.")
f.n("sk", 0, 5, "dec", "Status is\nSkipped?", "sys",
    d="The patient did not answer after the allowed recalls.")
f.n("ska", 1, 5, "proc", "Alert: 'Number\nskipped, please see\nthe station staff'", "sys",
    d="Staff may put the number back in the queue per RHU rule (Fig. {@station}).")
f.n("cp", 0, 6, "dec", "Visit\ncompleted?", "sys",
    d="All stations in the visit route are finished.")
f.n("B2", 1, 6, "opout", "B", cap="Dashboard, Fig. {@book}\n(shows 'Visit completed')")
f.n("wait", 0, 7, "proc", "Wait for live update\n(screen refreshes when\nthe queue changes)", "sys",
    d="Realtime subscription; the card changes as soon as staff call, recall, skip, transfer or complete.")
f.e("F", "vq")
f.e("vq", "ep", "No", s="R", t="L")
f.e("ep", "H", "Yes")
f.e("ep", "lo", "No", s="R", t="L")
f.e("lo", "end")
f.e("vq", "ci", "Yes")
f.e("ci", "nci", "No", s="R", t="L")
f.e("nci", "B1")
f.e("ci", "card", "Yes")
f.e("card", "called")
f.e("called", "calla", "Yes", s="R", t="L")
f.e("calla", "sk", s="B", t="T")
f.e("called", "sk", "No")
f.e("sk", "ska", "Yes", s="R", t="L")
f.e("ska", "cp", s="B", t="T")
f.e("sk", "cp", "No")
f.e("cp", "B2", "Yes", s="R", t="L")
f.e("cp", "wait", "No")
f.e("wait", "card", s="L", t="L", lane=-0.6)

# ------------------------------------------------------- family members
f = fig("fam", "Patient: own profile and family members (dependents)",
        "One account holder (e.g., a parent) can register and book for family members who share the "
        "same phone, each with their own patient ID and records. The account holder also edits their own profile here.")
f.n("H", 1, 0, "opin", "H")
f.n("own", 1, 1, "dec", "Edit own\nprofile?", "pat",
    d="Otherwise the account holder manages family members.")
f.n("edit", 3, 1, "io", "Edit basic info\n(contact, barangay,\nguardian)", "pat",
    d="Name and birthdate changes may need front-desk verification (RHU rule).")
f.n("eok", 3, 2, "dec", "Fields valid?", "sys",
    d="Same validation as registration.")
f.n("efix", 4, 2, "proc", "Show errors;\ncorrect entries", "sys",
    d="The patient corrects and resubmits.")
f.n("esave", 3, 3, "proc", "Save changes (audit\nlog keeps old values)", "sys", db=True,
    d="Old values are kept in the audit log.")
f.n("B0", 3, 4, "opout", "B", cap="Dashboard,\nFig. {@book}")
f.n("add", 1, 2, "dec", "Add a new family\nmember?", "pat",
    d="Otherwise the account holder edits an existing member.")
f.n("sel", 2, 2, "io", "Select the member\nto edit", "pat",
    d="Only members registered under this account are listed.")
f.n("cons", 1, 3, "proc", "Show Data Privacy\nconsent notice for the\nfamily member", "sys",
    d="The account holder gives consent on the member's behalf (as parent or guardian for minors).")
f.n("agree", 1, 4, "dec", "Account holder\nconsents for them?", "pat",
    d="Nothing is stored without consent.")
f.n("stop", 0, 4, "proc", "Stop; nothing\nsaved", "sys",
    d="The member can still be served as a walk-in.")
f.n("B1", 0, 5, "opout", "B", cap="Dashboard,\nFig. {@book}")
f.n("info", 1, 5, "io", "Enter or edit basic info\nand relationship to the\naccount holder", "pat",
    d="Same basic fields as registration. For minors the account holder is recorded as guardian.")
f.n("ok", 1, 6, "dec", "Required fields\ncomplete and\nvalid?", "sys",
    d="Same validation as registration.")
f.n("fix", 2, 6, "proc", "Highlight errors;\ncorrect entries", "sys",
    d="The account holder corrects and resubmits.")
f.n("dup", 1, 7, "dec", "Possible duplicate\n(same name and\nbirthdate)?", "sys",
    d="The member may already have a record from a walk-in visit.")
f.n("flag", 2, 7, "proc", "Flag for admin\nduplicate review\n(no automatic merge)", "sys",
    d="Reviewed in Fig. {@admin}.")
f.n("save", 1, 8, "proc", "Save member under this\naccount with own\npermanent patient ID", "sys", db=True,
    d="Each member has separate appointments, visits and queue numbers; the account holder sees them all.")
f.n("B2", 1, 9, "opout", "B", cap="Dashboard, Fig. {@book}")
f.e("H", "own")
f.e("own", "edit", "Yes", s="R", t="L")
f.e("edit", "eok")
f.e("eok", "efix", "No", s="R", t="L")
f.e("efix", "edit", s="T", t="R")
f.e("eok", "esave", "Yes")
f.e("esave", "B0")
f.e("own", "add", "No")
f.e("add", "sel", "No (edit)", s="R", t="L")
f.e("sel", "info", s="B", t="R")
f.e("add", "cons", "Yes")
f.e("cons", "agree")
f.e("agree", "stop", "No", s="L", t="R")
f.e("stop", "B1")
f.e("agree", "info", "Yes")
f.e("info", "ok")
f.e("ok", "fix", "No", s="R", t="L")
f.e("fix", "info", s="T", t="R")
f.e("ok", "dup", "Yes")
f.e("dup", "flag", "Yes", s="R", t="L")
f.e("flag", "save", s="B", t="T")
f.e("dup", "save", "No")
f.e("save", "B2")

# ------------------------------------------------------- staff login
f = fig("staff", "Staff site: login and modules by role",
        "Staff accounts are created by the admin; there is no public sign-up. The menu shows only "
        "the modules allowed for the user's role, and the database checks the role again on every request.")
f.n("S", 1, 0, "opin", "S")
f.n("cred", 1, 1, "io", "Enter staff email\nand password", "staff",
    d="Used by front-desk staff, station health staff and the admin.")
f.n("ok", 1, 2, "dec", "Login\nsuccessful?", "sys",
    d="Checked through Supabase Auth.")
f.n("err", 0, 2, "proc", "Show error; retry.\nForgotten password:\nadmin resets it", "sys",
    d="Staff passwords are reset by the admin or by emailed link.")
f.n("act", 1, 3, "dec", "Account active\n(not deactivated)?", "sys",
    d="Deactivated accounts (staff who left) cannot enter.")
f.n("deny", 2, 3, "proc", "Deny access; contact\nthe RHU admin", "sys",
    d="No data is shown.")
f.n("end1", 3, 3, "end", "End", code=False)
f.n("dash", 1, 4, "proc", "Load staff dashboard\nfor the user's role", "sys",
    d="Roles: front desk, station health staff (assigned to a station), admin.")
f.n("fd", 1, 5, "dec", "Open front desk?\n(front-desk role)", "staff",
    d="Check-in of booked patients and walk-in registration.")
f.n("G", 2, 5, "opout", "G", cap="Front desk, Fig. {@checkin}")
f.n("sq", 1, 6, "dec", "Open station queue?\n(health staff role)", "staff",
    d="The staff member sees the queue of their assigned station.")
f.n("D", 2, 6, "opout", "D", cap="Station queue, Fig. {@station}")
f.n("rp", 1, 7, "dec", "Open reports, map\nor prediction?", "staff",
    d="Available to authorized staff and the admin.")
f.n("R", 2, 7, "opout", "R", cap="Reports and map, Fig. {@reports}")
f.n("ad", 1, 8, "dec", "Open admin settings?\n(admin role)", "staff",
    d="Only the admin role sees this module.")
f.n("M", 2, 8, "opout", "M", cap="Admin settings, Fig. {@admin}")
f.n("out", 1, 9, "proc", "Log out", "staff",
    d="Ends the staff session; shared RHU computers should always be logged out.")
f.n("end2", 1, 10, "end", "End", code=False)
f.e("S", "cred")
f.e("cred", "ok")
f.e("ok", "err", "No", s="L", t="R")
f.e("err", "cred", s="T", t="L")
f.e("ok", "act", "Yes")
f.e("act", "deny", "No", s="R", t="L")
f.e("deny", "end1")
f.e("act", "dash", "Yes")
f.e("dash", "fd")
f.e("fd", "G", "Yes", s="R", t="L")
f.e("fd", "sq", "No")
f.e("sq", "D", "Yes", s="R", t="L")
f.e("sq", "rp", "No")
f.e("rp", "R", "Yes", s="R", t="L")
f.e("rp", "ad", "No")
f.e("ad", "M", "Yes", s="R", t="L")
f.e("ad", "out", "No")
f.e("out", "end2")

# ------------------------------------------------------- appointment check-in
f = fig("checkin", "Front desk: arrival and appointment check-in",
        "Every patient starts here on the day of the visit. Booked patients are verified and checked in; "
        "anyone without a valid booking for today is served as a walk-in (connector W).")
f.n("C", 1, 0, "opin", "C")
f.n("G", 0, 1, "opin", "G")
f.n("rcv", 1, 1, "proc", "Front-desk staff\nreceives the patient", "desk",
    d="The patient arrives at the RHU (from Fig. {@book}) and the front-desk staff has the check-in screen open (from Fig. {@staff}).")
f.n("hasb", 1, 2, "dec", "Has an online\nappointment?", "desk",
    d="Asked at the desk; the patient may show the reference number on their phone.")
f.n("W1", 2, 2, "opout", "W", cap="Walk-in, Fig. {@walkin}")
f.n("srch", 1, 3, "io", "Search by reference no.\nor name + birthdate", "desk",
    d="Either key finds the booking.")
f.n("fnd", 1, 4, "dec", "Booking found?", "sys",
    d="A wrong or forgotten reference number can be searched by name and birthdate instead.")
f.n("W2", 2, 4, "opout", "W", cap="Walk-in, Fig. {@walkin}")
f.n("today", 1, 5, "dec", "Booking is for today\nand still Booked?", "sys",
    d="Catches future-dated, cancelled and no-show bookings.")
f.n("why", 2, 5, "proc", "Explain status (future\ndate, cancelled or no-\nshow); serve as walk-in", "desk",
    d="A future booking stays as it is; the patient may still be seen today as a walk-in if the service is open.")
f.n("W3", 2, 6, "opout", "W", cap="Walk-in, Fig. {@walkin}")
f.n("idv", 1, 6, "proc", "Verify identity: name\nand birthdate (guardian\nfor minors)", "desk",
    d="Basic info that changed (e.g., contact number) may be updated here.")
f.n("idok", 1, 7, "dec", "Identity matches\nthe booking?", "desk",
    d="A booking is never used by a different person.")
f.n("nid", 2, 7, "proc", "Do not use this booking;\nserve the person as\na walk-in", "desk",
    d="The person is registered or found as themselves in Fig. {@walkin}.")
f.n("W4", 2, 8, "opout", "W", cap="Walk-in, Fig. {@walkin}")
f.n("cut", 1, 8, "dec", "Arrived before the\nno-show cutoff?", "sys",
    d="The cutoff is a configurable RHU rule (to be confirmed with the RHU).")
f.n("late", 0, 8, "proc", "Past cutoff: mark\nNo-show; serve as\nwalk-in if open", "desk", db=True,
    d="Late arrivals beyond the cutoff are not refused; they join as walk-ins.")
f.n("W5", 0, 9, "opout", "W", cap="Walk-in,\nFig. {@walkin}", cap_side="l")
f.n("chk", 1, 9, "proc", "Mark appointment\nChecked-in", "sys", db=True,
    d="Records checked_in_at. This is the patient's arrival time used for total time.")
f.n("K", 1, 10, "opout", "K", cap="Visit and queue\nnumber, Fig. {@queue}")
f.e("C", "rcv")
f.e("G", "rcv", s="R", t="L")
f.e("rcv", "hasb")
f.e("hasb", "W1", "No", s="R", t="L")
f.e("hasb", "srch", "Yes")
f.e("srch", "fnd")
f.e("fnd", "W2", "No", s="R", t="L")
f.e("fnd", "today", "Yes")
f.e("today", "why", "No", s="R", t="L")
f.e("why", "W3")
f.e("today", "idv", "Yes")
f.e("idv", "idok")
f.e("idok", "nid", "No", s="R", t="L")
f.e("nid", "W4")
f.e("idok", "cut", "Yes")
f.e("cut", "late", "No", s="L", t="R")
f.e("late", "W5")
f.e("cut", "chk", "Yes")
f.e("chk", "K")

# ------------------------------------------------------- walk-in
f = fig("walkin", "Front desk: walk-in registration",
        "For patients without a valid booking today, including those without a phone. "
        "The front-desk staff does the digital intake on the patient's behalf.")
f.n("W", 1, 0, "opin", "W")
f.n("srch", 1, 1, "io", "Search existing patient\nby name + birthdate", "desk",
    d="Always search first, to avoid duplicate records.")
f.n("fnd", 1, 2, "dec", "Patient record\nfound?", "sys",
    d="Returning patients already have a permanent patient ID.")
f.n("open", 2, 2, "proc", "Open record; confirm\nidentity; update basic\ninfo if changed", "desk", db=True,
    d="Changes are kept in the audit log.")
f.n("c4a", 2, 3, "conn", "4")
f.n("cons", 1, 3, "proc", "Read Data Privacy\nconsent notice to the\npatient", "desk",
    d="Shown on screen and read aloud if needed; same notice as the patient site.")
f.n("agree", 1, 4, "dec", "Patient or guardian\nconsents?", "pat",
    d="Consent is recorded with the profile.")
f.n("manual", 0, 4, "man", "Serve through the\nRHU's manual process\n(not in the system)", "desk",
    d="The RHU still serves the patient; only the digital record is not made.")
f.n("end1", 0, 5, "end", "End", code=False)
f.n("info", 1, 5, "io", "Enter basic info: name,\nbirthdate, sex, barangay,\ncontact, guardian if minor", "desk",
    d="Same fields as the patient site. Unknown values are saved as 'not provided', not left blank.")
f.n("ok", 1, 6, "dec", "Required fields\ncomplete and\nvalid?", "sys",
    d="Same validation rules as registration.")
f.n("fix", 2, 6, "proc", "Highlight errors;\ncorrect entries", "sys",
    d="Staff corrects the entry with the patient.")
f.n("dup", 1, 7, "dec", "Possible duplicate\n(same name and\nbirthdate)?", "sys",
    d="Catches spelling variants the search missed.")
f.n("flag", 2, 7, "proc", "Flag for admin\nduplicate review\n(no automatic merge)", "sys",
    d="Reviewed in Fig. {@admin}.")
f.n("save", 1, 8, "proc", "Save patient profile;\nassign permanent\npatient ID", "sys", db=True,
    d="The profile and consent record are stored.")
f.n("c4in", 0, 9, "conn", "4")
f.n("svc", 1, 9, "io", "Select the service\nrequested", "desk",
    d="E.g., consultation, prenatal, immunization, family planning.")
f.n("open2", 1, 10, "dec", "Service open today\nand under walk-in\ncapacity?", "sys",
    d="Uses the service schedule and the daily capacity set by the admin.")
f.n("no", 2, 10, "proc", "Explain; help book an\nonline slot for\nanother day", "desk",
    d="The patient may book through the patient site, or staff can help.")
f.n("end2", 2, 11, "end", "End", code=False)
f.n("K", 1, 11, "opout", "K", cap="Visit and queue\nnumber, Fig. {@queue}", cap_side="l")
f.e("W", "srch")
f.e("srch", "fnd")
f.e("fnd", "open", "Yes", s="R", t="L")
f.e("open", "c4a")
f.e("fnd", "cons", "No")
f.e("cons", "agree")
f.e("agree", "manual", "No", s="L", t="R")
f.e("manual", "end1")
f.e("agree", "info", "Yes")
f.e("info", "ok")
f.e("ok", "fix", "No", s="R", t="L")
f.e("fix", "info", s="T", t="R")
f.e("ok", "dup", "Yes")
f.e("dup", "flag", "Yes", s="R", t="L")
f.e("flag", "save", s="B", t="T")
f.e("dup", "save", "No")
f.e("save", "svc")
f.e("c4in", "svc", s="R", t="L")
f.e("svc", "open2")
f.e("open2", "no", "No", s="R", t="L")
f.e("no", "end2")
f.e("open2", "K", "Yes")

# ------------------------------------------------------- visit and queue number
f = fig("queue", "Creating the visit and the queue number",
        "One visit per patient per day and one queue number for the whole visit. The number stays "
        "with the patient from station to station.")
f.n("K", 1, 0, "opin", "K")
f.n("act", 1, 1, "dec", "Already has an\nactive visit\ntoday?", "sys",
    d="Prevents a second queue number for the same patient on the same day.")
f.n("reuse", 2, 1, "proc", "Reuse that visit and\nits queue number\n(no new number)", "sys",
    d="Used when a patient asks for another service on the same day.")
f.n("visit", 1, 2, "proc", "Create visit record\n(arrival = check-in\ntime)", "sys", db=True,
    d="The visit links the patient, the services and all station steps.")
f.n("pri", 1, 3, "dec", "Priority patient?\n(senior, PWD,\npregnant)", "desk",
    d="Staff confirms priority; the system never decides it. Priority groups follow the RHU's rule.")
f.n("mark", 0, 3, "proc", "Mark visit as priority\n(staff-confirmed)", "desk", db=True,
    d="Priority patients are listed first in every station queue.")
f.n("num", 1, 4, "proc", "Generate queue number\n(unique for the day;\nresets daily)", "sys", db=True,
    d="Created inside one transaction so two desks never get the same number.")
f.n("route", 1, 5, "proc", "Build or extend station\nroute for the service\n(from configuration)", "sys", db=True,
    d="Default RHU route: Step 1 Vital Signs, Step 2 PhilHealth verification / health assessment / photo consent, Step 3 Consultation, Step 4 Pharmacy. A service may skip a station if configured.")
f.n("enq", 1, 6, "proc", "Place patient in first\npending station queue:\nstatus Waiting", "sys", db=True,
    d="Records queued_at. Queue waiting time starts here.")
f.n("upd", 1, 7, "proc", "Update display, station\nqueues and patient\ndashboard (live)", "sys",
    d="Realtime broadcast to every screen.")
f.n("give", 1, 8, "man", "Give queue number to\npatient (slip or own\nphone); direct to station", "desk",
    d="Patients without phones keep a written or printed slip with the number.")
f.n("D", 1, 9, "opout", "D", cap="Station queue,\nFig. {@station}")
f.e("K", "act")
f.e("act", "reuse", "Yes", s="R", t="L")
f.e("reuse", "route", s="B", t="R")
f.e("act", "visit", "No")
f.e("visit", "pri")
f.e("pri", "mark", "Yes", s="L", t="R")
f.e("mark", "num", s="B", t="T")
f.e("pri", "num", "No")
f.e("num", "route")
f.e("route", "enq")
f.e("enq", "upd")
f.e("upd", "give")
f.e("give", "D")

# ------------------------------------------------------- station queue
f = fig("station", "Station queue: call, recall, skip and start service",
        "The same flow runs at every station (Vital Signs, PhilHealth / assessment, Consultation, "
        "Pharmacy). Names are never announced; the number is shown on the display and the patient's phone.")
f.n("D", 1, 0, "opin", "D")
f.n("openq", 1, 1, "proc", "Station staff opens\nthe queue of their\nstation", "hw",
    d="Each health staff account is assigned to a station.")
f.n("c5in", 0, 2, "conn", "5")
f.n("list", 1, 2, "proc", "List waiting patients:\npriority first, then by\ntime joined (live)", "sys",
    d="Queue order: staff-confirmed priority first, then first-come-first-served by queued_at.")
f.n("any", 1, 3, "dec", "Anyone\nwaiting?", "sys",
    d="An empty queue simply waits.")
f.n("idle", 2, 3, "proc", "Wait; list refreshes\nwhen a patient joins", "sys",
    d="Realtime update, no page reload needed.")
f.n("call", 1, 4, "proc", "Press 'Call next'", "hw",
    d="The system picks the first patient in queue order.")
f.n("lock", 1, 5, "dec", "Patient already\ncalled by another\nstaff? (lock)", "sys",
    d="Two staff pressing Call next at once never get the same patient.")
f.n("nxt", 0, 5, "proc", "Take the next\nwaiting patient", "sys",
    d="The lock moves to the next patient in order.")
f.n("called", 1, 6, "proc", "Status Called; record\ncalled_at; show number\non display and phone", "sys", db=True,
    d="Queue waiting time = called_at minus queued_at.")
f.n("came", 1, 7, "dec", "Patient comes to\nthe station?", "hw",
    d="Staff waits a short time set by the RHU.")
f.n("ver", 1, 8, "proc", "Verify queue number\nand identity\n(privately)", "hw",
    d="The name is checked at the station, never announced.")
f.n("right", 1, 9, "dec", "Right station for\nthis patient?", "hw",
    d="Catches patients who went to the wrong station.")
f.n("tr", 0, 9, "proc", "Transfer to the correct\nstation (same queue\nnumber)", "hw", db=True,
    d="The patient joins that station's queue as Waiting.")
f.n("D2", 0, 10, "opout", "D", cap="Correct\nstation queue", cap_side="l")
f.n("start", 1, 10, "proc", "Start service: status\nIn service; record\nservice_started_at", "hw", db=True,
    d="The patient is now being served at this station.")
f.n("J", 1, 11, "opout", "J", cap="Service at the\nstation, Fig. {@service}", cap_side="l")
f.n("lim", 2, 7, "dec", "Recall limit\nreached?", "sys",
    d="The number of recalls is an RHU rule (configurable).")
f.n("recall", 3, 7, "proc", "Recall: number shown\nagain on display\nand phone", "hw",
    d="Each recall is logged.")
f.n("skip", 2, 8, "proc", "Mark Skipped; record\nskipped_at; move to\nskipped list", "sys", db=True,
    d="The staff can call the next patient right away.")
f.n("ret", 2, 9, "dec", "Skipped patient\nreturns later?", "hw",
    d="The patient reports back to the station or front desk.")
f.n("requeue", 3, 9, "proc", "Put back as Waiting\nper RHU rule (same\nqueue number)", "hw", db=True,
    d="Where the patient goes back in line follows the RHU's rule.")
f.n("c5a", 4, 9, "conn", "5")
f.n("unserved", 2, 10, "proc", "Left unserved; closed\nat end of day\n(Fig. {@display})", "sys",
    d="The visit is marked Incomplete at closing time.")
f.n("endp", 2, 11, "end", "End (this patient)", code=False)
f.e("D", "openq")
f.e("openq", "list")
f.e("c5in", "list", s="R", t="L")
f.e("list", "any")
f.e("any", "idle", "No", s="R", t="L")
f.e("idle", "list", s="T", t="R")
f.e("any", "call", "Yes")
f.e("call", "lock")
f.e("lock", "nxt", "Yes", s="L", t="R")
f.e("nxt", "call", s="T", t="L")
f.e("lock", "called", "No")
f.e("called", "came")
f.e("came", "lim", "No", s="R", t="L")
f.e("lim", "recall", "No", s="R", t="L")
f.e("recall", "came", s="T", t="T", pts=[(None, 6.55), (1, None)])
f.e("lim", "skip", "Yes")
f.e("skip", "ret")
f.e("ret", "requeue", "Yes", s="R", t="L")
f.e("requeue", "c5a")
f.e("ret", "unserved", "No")
f.e("unserved", "endp")
f.e("came", "ver", "Yes")
f.e("ver", "right")
f.e("right", "tr", "No", s="L", t="R")
f.e("tr", "D2")
f.e("right", "start", "Yes")
f.e("start", "J")

# ------------------------------------------------------- service at station
f = fig("service", "Service at the station, transfer to the next station, and visit completion",
        "What is recorded at each of the four RHU stations, then how the same queue number moves to "
        "the next station. Clinical information (vital signs, diagnosis category) is entered by "
        "authorized health staff only.")
f.n("J", 0, 0, "opin", "J")
f.n("form", 0, 1, "proc", "Open the station's\nrecording form", "sys",
    d="The form depends on the station the staff member is assigned to.")
f.n("c6in", 1, 1, "conn", "6")
f.n("s1", 0, 2, "dec", "Station 1:\nVital Signs?", "sys",
    d="Step 1 of the RHU patient flow.")
f.n("s2", 1, 2, "dec", "Station 2: PhilHealth\n/ assessment?", "sys",
    d="Step 2 of the RHU patient flow.")
f.n("s3", 2, 2, "dec", "Station 3:\nConsultation?", "sys",
    d="Step 3; otherwise it is Step 4, Pharmacy.")
f.n("vs", 0, 3, "io", "Record vital signs: BP,\ntemp, pulse, weight,\nheight (optional)", "hw",
    d="Optional fields; not a full Individual Treatment Record.")
f.n("vsok", 0, 4, "dec", "Values within\nplausible range?", "sys",
    d="Catches typing errors such as a temperature of 375.")
f.n("ph", 1, 3, "proc", "Verify PhilHealth;\nhealth assessment;\nphoto consent", "hw",
    d="Non-members are still served; this step only records the check.")
f.n("phr", 1, 4, "io", "Record Step 2 done\n(PhilHealth status,\nphoto consent)", "hw",
    d="Yes/no and status fields only.")
f.n("cons", 2, 3, "proc", "Health professional\nconsults the patient", "hw",
    d="Diagnosis is the professional's judgment; the system does not diagnose.")
f.n("dx", 2, 4, "io", "Select diagnosis\ncategory from the\nconfigured list", "hw",
    d="Categories follow FHSIS morbidity grouping (list to be confirmed with the RHU). These are the input to predictive analytics.")
f.n("disp", 3, 3, "man", "Dispense medicines\n(paper prescription;\nno e-prescription)", "hw",
    d="E-prescription is out of scope.")
f.n("dr", 3, 4, "io", "Record dispensing\ndone", "hw",
    d="Only that dispensing took place; no drug inventory.")
f.n("valid", 1.5, 5, "dec", "Station record\ncomplete and valid?", "sys",
    d="Required fields of that station must be filled (e.g., a diagnosis category at Consultation).")
f.n("miss", 3, 5, "proc", "Show missing or\ninvalid fields", "sys",
    d="Staff completes the form.")
f.n("c6a", 3, 6, "conn", "6")
f.n("done", 1.5, 6, "proc", "Complete station step:\nrecord completed_at", "sys", db=True,
    d="Service time = completed_at minus service_started_at.")
f.n("ref", 1.5, 7, "dec", "Referred to another\nfacility? (Step 3)", "hw",
    d="A referral ends the visit at this RHU after consultation.")
f.n("refr", 3, 7, "proc", "Record referral;\ncancel remaining\nsteps", "hw", db=True,
    d="Remaining steps are closed as Cancelled (referral).")
f.n("add", 1.5, 8, "dec", "Another service\nneeded? (e.g.,\nimmunization)", "hw",
    d="The professional may add a service in the same visit.")
f.n("adds", 0, 8, "proc", "Add the service; its\nstations join the\nroute (same number)", "hw", db=True,
    d="No new queue number is created.")
f.n("med", 1.5, 9, "dec", "Consultation done\nand no medicine\nprescribed?", "hw",
    d="Pharmacy is only needed when medicine is prescribed.")
f.n("rmph", 0, 9, "proc", "Remove Pharmacy\nstep from route", "sys", db=True,
    d="The step is closed as Not needed.")
f.n("more", 1.5, 10, "dec", "Next pending station\nin the route?", "sys",
    d="Stations are visited in route order.")
f.n("trans", 1.5, 11, "proc", "Transfer: same queue no.\njoins next station queue\n(Waiting, queued_at)", "sys", db=True,
    d="The patient moves station to station with one number.")
f.n("D", 1.5, 12, "opout", "D", cap="Next station\nqueue, Fig. {@station}")
f.n("fin", 3, 10, "proc", "Finalize visit: Completed;\ntotal time = arrival to\ncompletion", "sys", db=True,
    d="Total time = visit completed time minus check-in time.")
f.n("upd", 3, 11, "proc", "Update display and\npatient dashboard", "sys",
    d="The number leaves the display; the patient sees 'Visit completed'.")
f.n("endv", 3, 12, "end", "End of visit", code=False)
f.e("J", "form")
f.e("c6in", "form", s="L", t="R")
f.e("form", "s1")
f.e("s1", "s2", "No", s="R", t="L")
f.e("s2", "s3", "No", s="R", t="L")
f.e("s3", "disp", "No (Pharmacy)", s="R", t="T")
f.e("s1", "vs", "Yes")
f.e("vs", "vsok")
f.e("vsok", "vs", "No: re-check", s="L", t="L", lane=-0.58)
f.e("vsok", "valid", "Yes", s="B", t="T")
f.e("s2", "ph", "Yes")
f.e("ph", "phr")
f.e("phr", "valid", s="B", t="T")
f.e("s3", "cons", "Yes")
f.e("cons", "dx")
f.e("dx", "valid", s="B", t="T")
f.e("disp", "dr")
f.e("dr", "valid", s="B", t="T")
f.e("valid", "miss", "No", s="R", t="L")
f.e("miss", "c6a")
f.e("valid", "done", "Yes")
f.e("done", "ref")
f.e("ref", "refr", "Yes", s="R", t="L")
f.e("refr", "fin", s="B", t="T")
f.e("ref", "add", "No")
f.e("add", "adds", "Yes", s="L", t="R")
f.e("adds", "med", s="B", t="T", lane=8.5)
f.e("add", "med", "No")
f.e("med", "rmph", "Yes", s="L", t="R")
f.e("rmph", "more", s="B", t="T", lane=9.55)
f.e("med", "more", "No")
f.e("more", "trans", "Yes")
f.e("trans", "D")
f.e("more", "fin", "No", s="R", t="L")
f.e("fin", "upd")
f.e("upd", "endv")

# ------------------------------------------------------- exceptions during the visit
f = fig("exc", "Exceptions during clinic hours",
        "Situations outside the normal path: emergencies, a patient leaving early, front-desk booking "
        "for a patient, and a station that closes or has no staff.")
f.n("s", 1, 0, "start", "Exception during\nclinic hours", code=False, w=170)
f.n("em", 1, 1, "dec", "Emergency case\narrives?", "staff",
    d="Emergencies are never made to wait for a queue number.")
f.n("ems", 2, 1, "man", "Serve at once, outside\nthe queue (clinical\njudgment)", "hw",
    d="The system never delays or ranks emergencies.")
f.n("emr", 3, 1, "proc", "Register afterwards;\nvisit marked Emergency\n(not in waiting time)", "desk", db=True,
    d="Counted in patient volume and the barangay map, excluded from queue waiting-time averages.")
f.n("e1", 4, 1, "end", "End", code=False, w=110)
f.n("lv", 1, 2, "dec", "Patient leaves and\ntells the staff?", "staff",
    d="E.g., the patient cannot wait any longer.")
f.n("lvm", 2, 2, "proc", "Mark visit Left;\nclose pending steps", "staff", db=True,
    d="Reported separately from completed visits.")
f.n("lvd", 3, 2, "proc", "Remove number from\ndisplay and queues", "sys",
    d="Realtime update to every screen.")
f.n("e2", 4, 2, "end", "End", code=False, w=110)
f.n("bk", 1, 3, "dec", "Front desk books\nfor a patient?", "desk",
    d="For patients without a phone or internet.")
f.n("bkf", 2, 3, "io", "Find or register the\npatient (as in\nFig. {@walkin})", "desk",
    d="Same search, consent and duplicate checks as walk-in registration.")
f.n("bks", 3, 3, "io", "Pick service, date and\nslot (same checks as\nFig. {@book})", "desk",
    d="Including the final capacity check, so the desk cannot overbook either.")
f.n("bkv", 4, 3, "proc", "Save booking; give\nreference no. on\na slip", "sys", db=True,
    d="The booking then follows the normal path from Fig. {@checkin}.")
f.n("e3", 4, 4, "end", "End", code=False, w=110)
f.n("sc", 1, 5, "dec", "Station closed or\nwithout staff?", "staff",
    d="E.g., the pharmacist is out or medicines ran out.")
f.n("scp", 2, 5, "proc", "Pause the station;\nrecord the reason", "staff", db=True,
    d="The pause is logged so waiting-time reports can explain the delay.")
f.n("sco", 3, 5, "dec", "Another station\ncan take over?", "staff",
    d="Decided by RHU staff, not by the system.")
f.n("scm", 3, 6, "proc", "Move waiting patients\nto that station (same\nqueue numbers)", "staff", db=True,
    d="Order is kept.")
f.n("e4", 3, 7, "end", "End", code=False, w=110)
f.n("scw", 4, 5, "proc", "Keep patients Waiting;\ndisplay shows 'Paused'", "sys",
    d="Patients see the pause on the display and their dashboards.")
f.n("e5", 4, 6, "end", "End", code=False, w=110)
f.n("e6", 1, 6, "end", "End (no exception)", code=False, w=160)
f.e("s", "em")
f.e("em", "ems", "Yes", s="R", t="L")
f.e("ems", "emr")
f.e("emr", "e1")
f.e("em", "lv", "No")
f.e("lv", "lvm", "Yes", s="R", t="L")
f.e("lvm", "lvd")
f.e("lvd", "e2")
f.e("lv", "bk", "No")
f.e("bk", "bkf", "Yes", s="R", t="L")
f.e("bkf", "bks")
f.e("bks", "bkv")
f.e("bkv", "e3")
f.e("bk", "sc", "No")
f.e("sc", "scp", "Yes", s="R", t="L")
f.e("scp", "sco")
f.e("sco", "scm", "Yes")
f.e("scm", "e4")
f.e("sco", "scw", "No", s="R", t="L")
f.e("scw", "e5")
f.e("sc", "e6", "No")

# ------------------------------------------------------- corrections
f = fig("fixes", "Correcting a mistake by staff",
        "Undoing a wrong queue action or entry. Nothing is silently overwritten: every correction keeps "
        "the old and new values in the audit log.")
f.n("s", 1, 0, "start", "Staff notices a wrong\nentry or queue action", code=False, w=190)
f.n("own", 1, 1, "dec", "Same day and the\nstaff's own entry?", "staff",
    d="Older entries, or another person's, are corrected by the admin.")
f.n("adm", 0, 1, "proc", "Admin makes the\ncorrection instead", "adm",
    d="The admin follows the same steps below.")
f.n("sk", 1, 2, "dec", "Patient wrongly\nskipped?", "staff",
    d="E.g., the patient was in the restroom.")
f.n("skf", 2, 2, "proc", "Restore to Waiting at\nthe original position", "staff", db=True,
    d="Uses the original queued_at, so the patient does not lose their place.")
f.n("cp", 1, 3, "dec", "Wrongly completed\nor transferred?", "staff",
    d="E.g., Complete pressed for the wrong number.")
f.n("cpf", 2, 3, "proc", "Reopen the step; return\npatient to that station\nqueue", "staff", db=True,
    d="The wrong next-station entry is cancelled.")
f.n("cl", 1, 4, "dec", "Wrong vital signs or\ndiagnosis category?", "hw",
    d="Clinical entries are corrected only by health staff.")
f.n("clf", 2, 4, "io", "Health staff edits the\nentry; reason required", "hw",
    d="Prediction counts update automatically from the corrected category.")
f.n("bi", 1, 5, "dec", "Wrong basic\ninfo?", "staff",
    d="Name, birthdate, barangay, contact.")
f.n("bif", 2, 5, "io", "Front desk corrects\nthe basic info", "desk",
    d="Barangay corrections move the visit on the map.")
f.n("none", 0, 5, "end", "End (nothing\nto correct)", code=False, w=150)
f.n("log", 1, 6, "proc", "Write audit log: old and\nnew values, who, when,\nreason", "sys", db=True,
    d="Viewable by the admin (Fig. {@admin2}).")
f.n("upd", 1, 7, "proc", "Update display, queues\nand dashboards", "sys",
    d="Realtime broadcast.")
f.n("end", 1, 8, "end", "End", code=False)
f.e("s", "own")
f.e("own", "adm", "No", s="L", t="R")
f.e("adm", "sk", s="B", t="T")
f.e("own", "sk", "Yes")
f.e("sk", "skf", "Yes", s="R", t="L")
f.e("skf", "log", s="R", t="R", lane=2.62)
f.e("sk", "cp", "No")
f.e("cp", "cpf", "Yes", s="R", t="L")
f.e("cpf", "log", s="R", t="R", lane=2.62)
f.e("cp", "cl", "No")
f.e("cl", "clf", "Yes", s="R", t="L")
f.e("clf", "log", s="R", t="R", lane=2.62)
f.e("cl", "bi", "No")
f.e("bi", "bif", "Yes", s="R", t="L")
f.e("bif", "log", s="R", t="R", lane=2.62)
f.e("bi", "none", "No", s="L", t="R")
f.e("log", "upd")
f.e("upd", "end")

# ------------------------------------------------------- display + automatic jobs
f = fig("display", "Public queue display and automatic system processes",
        "Left: the waiting-area screen, which reads a database view holding only queue number, station "
        "and status, so names cannot leak. Right: checks the system runs by itself.")
f.n("Q", 0, 0, "opin", "Q")
f.n("open", 0, 1, "proc", "Open display page on\nthe waiting-area\nscreen (no login)", "sys",
    d="Any browser on a TV or monitor in the waiting area.")
f.n("read", 0, 2, "proc", "Read public view: queue\nno., station, status\n(no names)", "sys",
    d="The view excludes every personal field by design.")
f.n("show", 0, 3, "disp", "Show 'Now serving' per\nstation and the next\nnumbers", "sys",
    d="Replaces voice-only announcements.")
f.n("conn", 0, 4, "dec", "Realtime\nconnection OK?", "sys",
    d="Detects a dropped internet connection.")
f.n("recon", 1, 4, "proc", "Show 'Reconnecting'\nand last update time;\nretry", "sys",
    d="Old numbers are clearly marked as not live.")
f.n("wait", 0, 5, "proc", "Wait for the next\nqueue change", "sys",
    d="A change is any call, recall, skip, transfer or completion.")
f.n("cl", 0, 6, "dec", "Display page\nclosed?", "staff",
    d="Closed at the end of the day by staff.")
f.n("end1", 0, 7, "end", "End", code=False)
f.n("tick", 3, 0, "start", "Scheduled check\n(every few minutes)", code=False, w=170)
f.n("ns", 3, 1, "dec", "Booking past the\nno-show cutoff and\nnot checked in?", "sys",
    d="Uses the cutoff set by the admin.")
f.n("nsm", 4, 1, "proc", "Mark No-show;\nrelease the slot", "sys", db=True,
    d="Shown on the patient's dashboard.")
f.n("close", 3, 2, "dec", "RHU closing\ntime reached?", "sys",
    d="Closing time comes from the RHU schedule.")
f.n("end2", 4, 2, "end", "End of this check", code=False, w=160)
f.n("shut", 3, 3, "proc", "Close open entries:\nWaiting/Skipped become\nNot served; visit\nIncomplete", "sys", db=True,
    d="Nothing stays open overnight; reports count these separately.")
f.n("reset", 3, 4, "proc", "Queue numbers reset\nfor the next day", "sys",
    d="Numbering starts again the next day.")
f.n("end3", 3, 5, "end", "End", code=False)
f.e("Q", "open")
f.e("open", "read")
f.e("read", "show")
f.e("show", "conn")
f.e("conn", "recon", "No", s="R", t="L")
f.e("recon", "read", s="T", t="R")
f.e("conn", "wait", "Yes")
f.e("wait", "cl")
f.e("cl", "end1", "Yes")
f.e("cl", "read", "No (change)", s="R", t="R", lane=1.62)
f.e("tick", "ns")
f.e("ns", "nsm", "Yes", s="R", t="L")
f.e("nsm", "close", s="B", t="T")
f.e("ns", "close", "No")
f.e("close", "end2", "No", s="R", t="L")
f.e("close", "shut", "Yes")
f.e("shut", "reset")
f.e("reset", "end3")

# ------------------------------------------------------- admin
f = fig("admin", "Admin: staff accounts, configuration, duplicate review and records",
        "Everything the RHU still has to confirm (services, schedules, slot limits, priority rules, "
        "diagnosis categories) lives in configuration, so it can change without changing the program.")
f.n("M", 0, 0, "opin", "M")
f.n("menu", 0, 1, "proc", "Show admin\nsettings menu", "sys",
    d="Visible to the admin role only.")
f.n("c7in", 1, 1, "conn", "7")
f.n("acc", 0, 2, "dec", "Manage staff\naccounts?", "adm",
    d="Staff accounts exist only if the admin creates them.")
f.n("acce", 1, 2, "io", "Create, edit or\ndeactivate account;\nset role and station", "adm",
    d="Also resets staff passwords. Deactivating keeps the staff member's past records.")
f.n("accok", 2, 2, "dec", "Email unique and\nrole valid?", "sys",
    d="One account per staff member.")
f.n("acceer", 2, 3, "proc", "Show error", "sys",
    d="The admin corrects the entry.")
f.n("accs", 3, 2, "proc", "Save account", "sys", db=True,
    d="Changes are written to the audit log.")
f.n("c7a", 4, 2, "conn", "7")
f.n("cfg", 0, 4, "dec", "Change services\nor schedules?", "adm",
    d="Placeholders are replaced here once the RHU confirms them.")
f.n("cfge", 1, 4, "io", "Edit services, stations,\nroutes, schedules, slot\nlimits, rules, categories", "adm",
    d="Includes the booking window, daily walk-in capacity, no-show cutoff, recall limit, priority groups, diagnosis categories and the barangay list.")
f.n("cfgs", 2, 4, "proc", "Validate and save\nconfiguration", "sys", db=True,
    d="Invalid values (e.g., zero capacity on an open day) are refused.")
f.n("aff", 3, 4, "dec", "Change affects\nbooked\nappointments?", "sys",
    d="For example a suspended service or a closed day.")
f.n("c7b", 4, 4, "conn", "7")
f.n("flag", 3, 5, "proc", "Flag affected bookings\n'Please reschedule'\n(no SMS)", "sys", db=True,
    d="Patients see the notice on their dashboard (Fig. {@book}, {@manage}).")
f.n("c7c", 4, 5, "conn", "7")
f.n("dup", 0, 6, "dec", "Review flagged\nduplicates?", "adm",
    d="Records flagged during registration or walk-in.")
f.n("cmp", 1, 6, "proc", "Compare the two records\n(name, birthdate, barangay,\ncontact, visits)", "adm",
    d="Side by side.")
f.n("same", 2, 6, "dec", "Same person?", "adm",
    d="A human decides; the system never merges on its own.")
f.n("diff", 3, 6, "proc", "Mark as different\npeople; clear flag", "adm", db=True,
    d="Both records stay.")
f.n("c7d", 4, 6, "conn", "7")
f.n("link", 2, 7, "proc", "Link under one patient\nID (history kept,\naudit logged)", "adm", db=True,
    d="All visits now belong to one patient ID.")
f.n("c7e", 3, 7, "conn", "7")
f.n("rec", 0, 8, "dec", "Search or correct\nintake records?", "adm",
    d="Patient intake records (basic information).")
f.n("rece", 1, 8, "proc", "Search patient; view or\ncorrect basic info\n(change is logged)", "adm", db=True,
    d="Clinical entries are corrected by the health staff who own them.")
f.n("c7f", 2, 8, "conn", "7")
f.n("N", 0, 9, "opout", "N", cap="More admin tasks,\nFig. {@admin2}")
f.e("M", "menu")
f.e("c7in", "menu", s="L", t="R")
f.e("menu", "acc")
f.e("acc", "acce", "Yes", s="R", t="L")
f.e("acce", "accok")
f.e("accok", "acceer", "No")
f.e("acceer", "acce", s="L", t="B")
f.e("accok", "accs", "Yes", s="R", t="L")
f.e("accs", "c7a")
f.e("acc", "cfg", "No")
f.e("cfg", "cfge", "Yes", s="R", t="L")
f.e("cfge", "cfgs")
f.e("cfgs", "aff")
f.e("aff", "c7b", "No", s="R", t="L")
f.e("aff", "flag", "Yes")
f.e("flag", "c7c")
f.e("cfg", "dup", "No")
f.e("dup", "cmp", "Yes", s="R", t="L")
f.e("cmp", "same")
f.e("same", "diff", "No", s="R", t="L")
f.e("diff", "c7d")
f.e("same", "link", "Yes")
f.e("link", "c7e")
f.e("dup", "rec", "No")
f.e("rec", "rece", "Yes", s="R", t="L")
f.e("rece", "c7f")
f.e("rec", "N", "No")

# ------------------------------------------------------- admin part 2
f = fig("admin2", "Admin: simulated datasets, audit log and data privacy requests",
        "Simulated data is loaded here and kept apart from real pilot records. Patient requests under "
        "the Data Privacy Act (RA 10173) are handled here too.")
f.n("N", 0, 0, "opin", "N")
f.n("sim", 0, 1, "dec", "Load a simulated\ndataset?", "adm",
    d="Used to build and test the map and prediction without real patient records.")
f.n("up", 1, 1, "io", "Upload simulated file\n(CSV of visits or\nweekly counts)", "adm",
    d="Made-up data only; never real names.")
f.n("ok", 2, 1, "dec", "Format and\nvalues valid?", "sys",
    d="Checks columns, barangay names, categories, dates and that counts are not negative.")
f.n("bad", 2, 2, "proc", "Show which rows\nare invalid", "sys",
    d="The admin fixes the file and uploads again.")
f.n("save", 3, 1, "proc", "Save tagged 'Simulated'\n(kept apart from pilot\nrecords)", "sys", db=True,
    d="Every chart built from it carries the Simulated label; it never mixes into real reports.")
f.n("M1", 4, 1, "opout", "M", cap="Admin menu,\nFig. {@admin}")
f.n("aud", 0, 3, "dec", "View audit log?", "adm",
    d="Evidence for reliability and for privacy accountability.")
f.n("audv", 1, 3, "proc", "Filter and view who\nchanged what, and when", "adm",
    d="Read-only; the log itself cannot be edited.")
f.n("M2", 2, 3, "opout", "M", cap="Admin menu,\nFig. {@admin}")
f.n("dp", 0, 4, "dec", "Data privacy request\nfrom a patient?", "adm",
    d="RA 10173 rights: to withdraw consent, to have data erased.")
f.n("idv", 1, 4, "proc", "Verify identity of the\npatient or guardian", "adm",
    d="Requests are never acted on without identity checks.")
f.n("kind", 2, 4, "dec", "Withdraw consent\nor delete data?", "adm",
    d="Deletion follows the RHU's record-keeping rules (to confirm with the RHU Data Protection Officer).")
f.n("wd", 3, 4, "proc", "Deactivate account;\nno new data collected", "sys", db=True,
    d="Past visit counts stay for reports.")
f.n("M3", 4, 4, "opout", "M", cap="Admin menu,\nFig. {@admin}")
f.n("del", 2, 5, "proc", "Remove personal data;\nkeep only anonymous\ncounts", "sys", db=True,
    d="Name and contact details are erased; counts by barangay and service remain.")
f.n("M4", 3, 5, "opout", "M", cap="Admin menu,\nFig. {@admin}")
f.n("out", 0, 6, "proc", "Log out", "adm",
    d="Ends the admin session.")
f.n("end", 0, 7, "end", "End", code=False)
f.e("N", "sim")
f.e("sim", "up", "Yes", s="R", t="L")
f.e("up", "ok")
f.e("ok", "bad", "No")
f.e("bad", "up", s="L", t="B")
f.e("ok", "save", "Yes", s="R", t="L")
f.e("save", "M1")
f.e("sim", "aud", "No")
f.e("aud", "audv", "Yes", s="R", t="L")
f.e("audv", "M2")
f.e("aud", "dp", "No")
f.e("dp", "idv", "Yes", s="R", t="L")
f.e("idv", "kind")
f.e("kind", "wd", "Withdraw", s="R", t="L")
f.e("wd", "M3")
f.e("kind", "del", "Delete")
f.e("del", "M4")
f.e("dp", "out", "No")
f.e("out", "end")

# ------------------------------------------------------- reports + map
f = fig("reports", "Staff dashboard reports and the barangay health service map",
        "Left: patient volume and waiting time from the queue timestamps. Right: the barangay heat map "
        "(Objective 2), which is descriptive only: it shows where patients come from and which services "
        "they availed, not disease or health status.")
f.n("R", 1, 0, "opin", "R")
f.n("od", 1, 1, "dec", "Open operational\ndashboard?", "staff",
    d="Patient volume and waiting time.")
f.n("om", 3, 1, "dec", "Open barangay\nservice map?", "staff",
    d="Otherwise the staff member wants the prediction panel.")
f.n("P", 4, 1, "opout", "P", cap="Prediction,\nFig. {@predict}")
f.n("flt", 1, 2, "io", "Choose date range,\nservice, station", "staff",
    d="Defaults to today.")
f.n("rd", 1, 3, "proc", "Read visits and station\nstep timestamps", "sys",
    d="Only rows the role may see (Row Level Security).")
f.n("rf", 1, 4, "dec", "Records found for\nthe filters?", "sys",
    d="An empty period is reported as empty, not as zero waiting time.")
f.n("none", 0, 4, "proc", "Show 'No records\nfor this period'", "sys",
    d="Staff may change the filters.")
f.n("vol", 1, 5, "proc", "Compute patient volume\n(by day, service, station,\nbarangay)", "sys",
    d="Counts of visits and station steps.")
f.n("wt", 1, 6, "proc", "Compute queue wait\n(queued to called) and\ntotal time (arrival to\ncompleted)", "sys",
    d="The two waiting-time measures defined in Chapter I. Skipped and unserved entries are reported separately.")
f.n("ch", 1, 7, "disp", "Show charts and tables\non staff dashboard", "sys",
    d="Averages, peak hours and per-station waiting.")
f.n("exp", 1, 8, "dec", "Export or print\nthe report?", "staff",
    d="Answers the 2 to 7 days currently spent preparing reports.")
f.n("expo", 2, 8, "proc", "Generate PDF or\nspreadsheet for the\nchosen period", "sys",
    d="Same numbers as the screen; simulated data is labelled as such.")
f.n("rv", 1, 9, "proc", "Staff reviews\noperations", "staff",
    d="Used for staffing and scheduling decisions outside the system.")
f.n("end1", 1, 10, "end", "End", code=False)
f.n("mf", 3, 2, "io", "Choose date range,\nservice and data\n(pilot or simulated)", "staff",
    d="All services or one service. Simulated data is always labelled on the map.")
f.n("agg", 3, 3, "proc", "Count patients by\nbarangay and service\navailed", "sys",
    d="23 barangays of Luisiana plus 'Outside Luisiana'.")
f.n("mr", 3, 4, "dec", "Any records?", "sys",
    d="Empty periods still draw the map.")
f.n("mnone", 4, 4, "proc", "Show empty map with\n'No records' note", "sys",
    d="Staff may change the filters.")
f.n("heat", 3, 5, "disp", "Draw heat map: darker\n= more patients; counts\nshown, not rates", "sys",
    d="Counts, not rates: rates need population data that belongs to FHSIS/PSA.")
f.n("out", 3, 6, "proc", "List 'Outside Luisiana'\nand unknown barangay\nseparately", "sys",
    d="They cannot be placed on the municipal map, so they are listed beside it.")
f.n("read", 3, 7, "proc", "Staff reads service\nuse by barangay\n(descriptive only)", "staff",
    d="Possible disease trends are in a separate panel (Fig. {@predict}).")
f.n("end2", 3, 8, "end", "End", code=False)
f.e("R", "od")
f.e("od", "om", "No", s="R", t="L")
f.e("om", "P", "No", s="R", t="L")
f.e("od", "flt", "Yes")
f.e("flt", "rd")
f.e("rd", "rf")
f.e("rf", "none", "No", s="L", t="R")
f.e("none", "flt", s="T", t="L")
f.e("rf", "vol", "Yes")
f.e("vol", "wt")
f.e("wt", "ch")
f.e("ch", "exp")
f.e("exp", "expo", "Yes", s="R", t="L")
f.e("expo", "rv", s="B", t="T")
f.e("exp", "rv", "No")
f.e("rv", "end1")
f.e("om", "mf", "Yes")
f.e("mf", "agg")
f.e("agg", "mr")
f.e("mr", "mnone", "No", s="R", t="L")
f.e("mnone", "mf", s="T", t="R")
f.e("mr", "heat", "Yes")
f.e("heat", "out")
f.e("out", "read")
f.e("read", "end2")

# ------------------------------------------------------- prediction
f = fig("predict", "Predictive analytics: possible disease trend (simulated data)",
        "A separate panel from the barangay map. Every output carries the label "
        "'Simulated data · possible trend for staff review · not a diagnosis'. "
        "No outbreak declarations and no automatic patient prioritization.")
f.n("P", 1, 0, "opin", "P")
f.n("pick", 1, 1, "io", "Choose barangay(s) and\ndiagnosis category", "staff",
    d="Categories are the ones selected by health staff at consultation (Fig. {@service}).")
f.n("load", 1, 2, "proc", "Load weekly case counts\nper barangay and\ncategory (simulated)", "sys",
    d="Simulated datasets during the study (Chapter I Definitions; RA 10173).")
f.n("enough", 1, 3, "dec", "Enough weeks\nof data?", "sys",
    d="The minimum number of weeks is set by the researchers.")
f.n("few", 2, 3, "proc", "Show 'Not enough data;\nno prediction'", "sys",
    d="Nothing is forecast from too little data.")
f.n("end1", 3, 3, "end", "End", code=False)
f.n("hold", 1, 4, "proc", "Hold out the most\nrecent weeks as a\ntest set", "sys",
    d="Tests each method on weeks it has not seen.")
f.n("fc", 1, 5, "proc", "Forecast test weeks with\n(a) moving average and\n(b) simple model*", "sys",
    d="*Linear regression or exponential smoothing (the team picks one and names it in the thesis).")
f.n("mae", 1, 6, "proc", "Compute mean absolute\nerror (MAE) of each", "sys",
    d="MAE = average of |actual - forecast| over the test weeks.")
f.n("cmp", 1, 7, "dec", "Simple model error\nlower than moving\naverage error?", "sys",
    d="The simpler baseline wins ties.")
f.n("usem", 2, 7, "proc", "Use the simple\nmodel", "sys",
    d="It beat the baseline on held-out weeks.")
f.n("useb", 0, 7, "proc", "Use the moving\naverage baseline", "sys",
    d="The baseline was as good or better.")
f.n("next", 1, 8, "proc", "Refit the chosen method\non all weeks; forecast\nthe next week(s)", "sys",
    d="Produces the forecast that is shown.")
f.n("up", 1, 9, "dec", "Forecast above the\nrecent average?", "sys",
    d="A possible increase, nothing more.")
f.n("mark", 2, 9, "proc", "Mark 'Possible\nincreasing trend,\nfor review'", "sys",
    d="Wording never says outbreak or confirmed cases.")
f.n("show", 1, 10, "disp", "Show chart (actual vs\nforecast), method, MAE\nand the label", "sys",
    d="Label: 'Simulated data · possible trend for staff review · not a diagnosis'.")
f.n("rev", 1, 11, "proc", "Staff reviews the\nanalytical output", "staff",
    d="Clinical judgment stays with the health professional.")
f.n("act", 1, 12, "dec", "Staff decides\nto act?", "staff",
    d="The decision is the staff's, not the system's.")
f.n("plan", 2, 12, "man", "Plan action outside\nthe system (no\nautomatic alerts)", "staff",
    d="E.g., an information drive in a barangay, decided by the RHU.")
f.n("end2", 1, 13, "end", "End", code=False)
f.e("P", "pick")
f.e("pick", "load")
f.e("load", "enough")
f.e("enough", "few", "No", s="R", t="L")
f.e("few", "end1")
f.e("enough", "hold", "Yes")
f.e("hold", "fc")
f.e("fc", "mae")
f.e("mae", "cmp")
f.e("cmp", "usem", "Yes", s="R", t="L")
f.e("cmp", "useb", "No", s="L", t="R")
f.e("usem", "next", s="B", t="T")
f.e("useb", "next", s="B", t="T")
f.e("next", "up")
f.e("up", "mark", "Yes", s="R", t="L")
f.e("mark", "show", s="B", t="T")
f.e("up", "show", "No")
f.e("show", "rev")
f.e("rev", "act")
f.e("act", "plan", "Yes", s="R", t="L")
f.e("plan", "end2", s="B", t="R")
f.e("act", "end2", "No")

# ------------------------------------------------------- database
f = fig("db", "Centralized database: how every read and write is handled",
        "Objective 3 (integration): the patient site, staff site and display share one Supabase database. "
        "This is how each request is checked, saved and broadcast.")
f.n("s", 1, 0, "start", "A screen sends a\nread or write request", code=False, w=190)
f.n("pub", 1, 1, "dec", "Public display\nrequest?", "sys",
    d="The only request allowed without login.")
f.n("pv", 2, 1, "proc", "Read public queue view\nonly (number, station,\nstatus)", "sys",
    d="No names or personal fields can be returned.")
f.n("e1", 3, 1, "end", "Return data", code=False, w=120)
f.n("sess", 1, 2, "dec", "Signed in with a\nvalid session?", "sys",
    d="Expired sessions must log in again.")
f.n("rj", 2, 2, "proc", "Reject; ask the\nuser to log in", "sys",
    d="Nothing is read or written.")
f.n("e2", 3, 2, "end", "End", code=False, w=120)
f.n("rls", 1, 3, "dec", "Row Level\nSecurity: role allowed\nfor these rows?", "sys",
    d="Patients: own rows only. Staff: what their role needs. Admin: configuration and accounts.")
f.n("dn", 2, 3, "proc", "Deny and log the\nattempt", "sys",
    d="Logged for the reliability and security review.")
f.n("e3", 3, 3, "end", "End", code=False, w=120)
f.n("wr", 1, 4, "dec", "Write request?", "sys",
    d="Reads and writes take different paths.")
f.n("rr", 2, 4, "proc", "Return only the\npermitted rows", "sys",
    d="Filtered by the database, not by the screen.")
f.n("e4", 3, 4, "end", "Return data", code=False, w=120)
f.n("val", 1, 5, "dec", "Data valid?\n(no overbooking,\nunique number)", "sys",
    d="Rules enforced in the database so no screen can bypass them.")
f.n("rje", 2, 5, "proc", "Reject; return error\nmessage to the screen", "sys",
    d="The screen shows what to fix.")
f.n("e5", 3, 5, "end", "End", code=False, w=120)
f.n("tx", 1, 6, "proc", "Save in one transaction\nwith timestamps", "sys", db=True,
    d="All-or-nothing: a half-saved check-in is impossible.")
f.n("store", 0, 6, "db", "Patients, appointments,\nvisits, station steps,\nclinical entries,\nconfiguration, logs", "sys", w=190, code=False)
f.n("log", 1, 7, "proc", "Write audit and queue\nevent log", "sys",
    d="Join, call, start service, complete: the system logs used in Chapter III.")
f.n("bc", 1, 8, "proc", "Broadcast the change\nin real time", "sys",
    d="Supabase Realtime.")
f.n("ref", 1, 9, "proc", "Display, staff queues\nand patient dashboards\nrefresh", "sys",
    d="All three stay consistent (reliability criterion).")
f.n("end", 1, 10, "end", "End", code=False)
f.e("s", "pub")
f.e("pub", "pv", "Yes", s="R", t="L")
f.e("pv", "e1")
f.e("pub", "sess", "No")
f.e("sess", "rj", "No", s="R", t="L")
f.e("rj", "e2")
f.e("sess", "rls", "Yes")
f.e("rls", "dn", "No", s="R", t="L")
f.e("dn", "e3")
f.e("rls", "wr", "Yes")
f.e("wr", "rr", "No (read)", s="R", t="L")
f.e("rr", "e4")
f.e("wr", "val", "Yes")
f.e("val", "rje", "No", s="R", t="L")
f.e("rje", "e5")
f.e("val", "tx", "Yes")
f.e("tx", "store", s="L", t="R", dashed=True)
f.e("tx", "log")
f.e("log", "bc")
f.e("bc", "ref")
f.e("ref", "end")

# ------------------------------------------------------- outage
f = fig("outage", "System or internet outage at the RHU",
        "Reliability: the RHU never stops serving patients because the system is down. Work continues "
        "on paper and is encoded once the system is back.")
f.n("s", 1, 0, "start", "Staff find the system\nunreachable", code=False, w=190)
f.n("short", 1, 1, "dec", "Back within a short\nwait (RHU rule)?", "staff",
    d="Brief drops are handled by the reconnect step of each screen.")
f.n("res", 2, 1, "proc", "Resume; screens reload\nthe latest queue", "sys",
    d="Nothing was lost; every action was saved before the drop.")
f.n("e1", 3, 1, "end", "End", code=False, w=110)
f.n("man", 1, 2, "man", "Switch to manual: paper\nqueue numbers and RHU\nforms", "staff",
    d="The RHU's usual way of working before IntakeQueue.")
f.n("log", 1, 3, "man", "Write queue no., times\nand services on a\npaper log", "staff",
    d="Times are needed later for the records.")
f.n("back", 1, 4, "dec", "System back\nonline?", "sys",
    d="Checked by staff.")
f.n("cont", 2, 4, "proc", "Continue the manual\nprocess", "staff",
    d="Until the system returns.")
f.n("enc", 1, 5, "io", "Encode paper records:\npatients, visits, steps,\ndiagnosis category", "staff",
    d="Front desk encodes intake; health staff encode clinical entries.")
f.n("ok", 1, 6, "dec", "Valid and not a\nduplicate?", "sys",
    d="Same validation and duplicate checks as normal entry.")
f.n("fix", 2, 6, "proc", "Correct, or flag for\nduplicate review", "staff",
    d="Duplicates go to the admin review (Fig. {@admin}).")
f.n("save", 1, 7, "proc", "Save flagged 'Encoded\nafter outage' with\ntimes from the paper log", "sys", db=True,
    d="Keeps the map and prediction counts complete.")
f.n("rep", 1, 8, "proc", "Leave the outage period\nout of waiting-time\naverages; report it", "sys",
    d="Waiting times from paper are not as exact as system timestamps.")
f.n("end", 1, 9, "end", "End", code=False)
f.e("s", "short")
f.e("short", "res", "Yes", s="R", t="L")
f.e("res", "e1")
f.e("short", "man", "No")
f.e("man", "log")
f.e("log", "back")
f.e("back", "cont", "No", s="R", t="L")
f.e("cont", "log", s="T", t="R")
f.e("back", "enc", "Yes")
f.e("enc", "ok")
f.e("ok", "fix", "No", s="R", t="L")
f.e("fix", "enc", s="T", t="R")
f.e("ok", "save", "Yes")
f.e("save", "rep")
f.e("rep", "end")

# ------------------------------------------------------- research procedure
f = fig("research", "Research procedure, pilot testing and evaluation",
        "Objective 4. This is the study's procedure from Chapter III, not a screen of the system. "
        "The system supports it with test cases and logs; the evaluation itself is a questionnaire.")
f.n("s", 1, 0, "start", "Start of study", code=False)
f.n("plan", 1, 1, "proc", "Planning: interviews,\nforms, patient flow,\nRHU and LGU permission", "res",
    d="RHU Luisiana (pilot site) and RHU Lucban (comparison).")
f.n("des", 1, 2, "proc", "Design: architecture, GUI,\nflowchart, database,\nqueue and booking rules", "res",
    d="Rules are agreed with the RHU.")
f.n("rhu", 1, 3, "dec", "RHU confirmed\nservices, priority\nand categories?", "res",
    d="Until confirmed, values stay as placeholders in configuration.")
f.n("ph", 2, 3, "proc", "Keep placeholders in\nconfiguration; revise\nwith the RHU", "res",
    d="The design does not wait on these values.")
f.n("code", 1, 4, "proc", "Coding: patient site,\nstaff and admin site, map,\nprediction (simulated)", "res",
    d="Prediction is built last.")
f.n("integ", 1, 5, "proc", "Integration: one system,\none centralized database", "res",
    d="Objective 3.")
f.n("test", 1, 6, "proc", "Testing: test case for\nevery function, plus\nresponse times", "res",
    d="Registration, booking, check-in, call next, station transfer, map, trend prediction.")
f.n("pass", 1, 7, "dec", "All test cases\npassed?", "res",
    d="Each test case is marked passed or failed.")
f.n("fixd", 2, 7, "proc", "Fix defects and\nretest", "res",
    d="Repeat until no major error remains.")
f.n("c8a", 1, 8, "conn", "8")
f.n("c8b", 3, 0, "conn", "8")
f.n("cons", 3, 1, "proc", "Written consent of RHU,\nLGU and every\nparticipant", "res",
    d="Participation is voluntary.")
f.n("valq", 3, 2, "proc", "Validate questionnaire:\nadviser, IT expert, RHU\nhealth professional", "res",
    d="Then a small trial with non-respondents.")
f.n("pilot", 3, 3, "proc", "Pilot test at RHU Luisiana:\n10 staff, 30 to 50 patients\n(18 and above)", "res",
    d="Staff by total enumeration; patients by purposive sampling.")
f.n("logs", 3, 4, "proc", "Collect system logs\n(join, call, start,\ncomplete) and results", "res",
    d="Objective evidence for functionality, reliability and efficiency.")
f.n("q", 3, 5, "io", "Administer 5-point\nLikert questionnaire", "res",
    d="Separate item sets for patients and RHU personnel.")
f.n("wam", 3, 6, "proc", "Compute weighted average\nmean per criterion and\nfor the whole system", "res",
    d="Functionality, usability, efficiency, reliability. WAM = sum(f x w) / N.")
f.n("int", 3, 7, "proc", "Interpret: 4.21-5.00\nStrongly Agree ... 1.00-\n1.80 Strongly Disagree", "res",
    d="Scale from Chapter III, Statistical Treatment.")
f.n("del", 3, 8, "proc", "Delete pilot personal\ndata after the study\n(RA 10173)", "res",
    d="Survey results are reported in aggregate only.")
f.n("end", 3, 9, "end", "End of study", code=False)
f.e("s", "plan")
f.e("plan", "des")
f.e("des", "rhu")
f.e("rhu", "ph", "No", s="R", t="L")
f.e("ph", "code", s="B", t="R")
f.e("rhu", "code", "Yes")
f.e("code", "integ")
f.e("integ", "test")
f.e("test", "pass")
f.e("pass", "fixd", "No", s="R", t="L")
f.e("fixd", "test", s="T", t="R")
f.e("pass", "c8a", "Yes")
f.e("c8b", "cons")
f.e("cons", "valq")
f.e("valq", "pilot")
f.e("pilot", "logs")
f.e("logs", "q")
f.e("q", "wam")
f.e("wam", "int")
f.e("int", "del")
f.e("del", "end")
