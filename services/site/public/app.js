// The page works without this file. It adds the theme switch, the demo inbox and the copy button.
// Nothing is stored and nothing is sent.
const root = document.documentElement
const all = selector => [...document.querySelectorAll(selector)]
const calm = matchMedia("(prefers-reduced-motion: reduce)")

const shot = document.getElementById("shot")
if (shot) {
  const look = { t: "hyprpost", m: matchMedia("(prefers-color-scheme: light)").matches ? "light" : "dark", view: "inbox" }
  const alt = {
    inbox: "The Hyprpost window: a unified inbox on the left, an open conversation about a flight on the right.",
    calendar: "The Hyprpost calendar: a week with events from three accounts in different colors."
  }
  const file = view => `/img/${look.t}-${look.m}-${view}.webp`
  // The pictures name their own files now, not the system's light or dark mode.
  all("picture source").forEach(s => s.remove())
  const draw = () => {
    root.dataset.theme = look.t
    root.dataset.mode = look.m
    shot.src = file(look.view)
    shot.alt = alt[look.view]
    all("[data-shot]").forEach(i => { i.src = file(i.dataset.shot) })
    for (const key of ["t", "m", "view"])
      all(`.controls [data-${key}]`).forEach(b => b.setAttribute("aria-pressed", String(b.dataset[key] === look[key])))
  }
  let turn = 0
  async function change(key, value) {
    if (look[key] === value) return
    look[key] = value
    const mine = ++turn
    const next = new Image()
    next.src = file(look.view)
    await next.decode().catch(() => {})
    if (mine !== turn) return
    if (document.startViewTransition && !calm.matches && key !== "view") document.startViewTransition(draw)
    else draw()
  }
  document.querySelector(".controls").hidden = false
  document.querySelector(".controls").addEventListener("click", event => {
    const button = event.target.closest("button")
    if (!button) return
    const key = ["t", "m", "view"].find(k => button.dataset[k])
    change(key, button.dataset[key])
  })
  draw()
}

const list = document.getElementById("demo")
if (list) {
  let mails = [
    ["Lina Haddad", "Flight change for Friday", "09:41", true],
    ["Omar Farouk", "Re: March invoice", "09:02", true],
    ["Sara Nabil", "Dinner Thursday?", "08:55", false],
    ["Ledgerly", "Your receipt from Flyrail", "Mon", false],
    ["Karim Mansour", "Contract draft v3", "Mon", false],
    ["Nour Saleh", "Lease renewal", "Sun", false]
  ].map(([from, subject, time, unread], id) => ({ id, from, subject, time, unread, star: false }))
  let at = 0
  let past = []
  const say = text => { document.getElementById("demo-say").textContent = text }
  function draw() {
    const unread = mails.filter(m => m.unread).length
    document.getElementById("demo-count").textContent = unread ? `${unread} unread` : ""
    list.replaceChildren(...mails.map((m, i) => {
      const row = document.createElement("li")
      row.id = `mail-${m.id}`
      row.role = "option"
      row.ariaSelected = String(i === at)
      row.className = m.unread ? "unread" : ""
      const part = (tag, name, text) => Object.assign(document.createElement(tag), { className: name, textContent: text })
      const from = part("b", "", "")
      if (m.star) from.append(part("span", "star", "★"))
      from.append(m.from)
      row.append(part("span", "dot", ""), from, part("time", "", m.time), part("span", "sub", m.subject))
      row.onclick = () => { at = i; draw() }
      return row
    }))
    if (!mails.length) {
      const row = document.createElement("li")
      row.className = "done"
      row.textContent = "Inbox zero. Press Z to bring them back."
      list.append(row)
    }
    if (mails[at]) list.setAttribute("aria-activedescendant", `mail-${mails[at].id}`)
    else list.removeAttribute("aria-activedescendant")
  }
  function press(key) {
    const mail = mails[at]
    const keep = () => past.push({ mails: mails.map(m => ({ ...m })), at })
    if (key === "j") at = Math.min(at + 1, mails.length - 1)
    else if (key === "k") at = Math.max(at - 1, 0)
    else if (key === "z") {
      const last = past.pop()
      if (!last) return say("Nothing to undo"), true
      ;({ mails, at } = last)
      say("Undone")
    } else if (!mail) return "esu".includes(key)
    else if (key === "e") { keep(); mails.splice(at, 1); at = Math.max(0, Math.min(at, mails.length - 1)); say(`Archived “${mail.subject}”`) }
    else if (key === "s") { keep(); mail.star = !mail.star; say(mail.star ? "Starred" : "Star removed") }
    else if (key === "u") { keep(); mail.unread = !mail.unread; say(mail.unread ? "Marked as unread" : "Marked as read") }
    else return false
    draw()
    return true
  }
  list.addEventListener("keydown", event => {
    if (event.ctrlKey || event.metaKey || event.altKey) return
    const key = { ArrowDown: "j", ArrowUp: "k" }[event.key] ?? event.key.toLowerCase()
    if (key.length === 1 && press(key)) event.preventDefault()
  })
  document.querySelector(".demo-keys").addEventListener("click", event => {
    const button = event.target.closest("button")
    if (button) press(button.dataset.key)
  })
  draw()
}

const copy = document.getElementById("copy")
if (copy && navigator.clipboard) {
  copy.hidden = false
  copy.addEventListener("click", async () => {
    await navigator.clipboard.writeText(document.getElementById("cmd").textContent)
    copy.textContent = "Copied"
    setTimeout(() => { copy.textContent = "Copy" }, 1600)
  })
}
