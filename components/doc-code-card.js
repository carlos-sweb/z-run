/* global m */
(function () {
  "use strict";

  const { highlightCode, Icon } = window.ZRUN;

  const DocCodeCard = {
    oninit(vnode) {
      vnode.state.copied = false;
      vnode.state.timer = null;
    },
    onremove(vnode) {
      if (vnode.state.timer) clearTimeout(vnode.state.timer);
    },
    view(vnode) {
      const { code, lang = "js", ui } = vnode.attrs;
      const copied = vnode.state.copied;
      const onCopy = () => {
        const done = () => {
          vnode.state.copied = true;
          m.redraw();
          if (vnode.state.timer) clearTimeout(vnode.state.timer);
          vnode.state.timer = setTimeout(() => {
            vnode.state.copied = false;
            m.redraw();
          }, 1800);
        };
        if (navigator.clipboard && navigator.clipboard.writeText) {
          navigator.clipboard.writeText(code).then(done).catch(done);
        } else {
          done();
        }
      };
      return m("div", { class: "card-surface rounded-2xl overflow-hidden" }, [
        m("div", { class: "flex items-center justify-between px-4 py-2 bg-[#171A23] border-b border-[#262A36]" }, [
          m("span", { class: "font-mono text-[11px] uppercase tracking-wider text-[#949BA8]" }, lang),
          m(
            "button",
            {
              type: "button",
              onclick: onCopy,
              class:
                "inline-flex items-center gap-1.5 px-2.5 py-1 rounded-md text-xs font-medium transition-colors cursor-pointer " +
                (copied
                  ? "bg-[#4ADE80]/15 text-[#16A34A] dark:text-[#4ADE80] border border-[#4ADE80]/40"
                  : "bg-[#1B1E27] text-[#949BA8] hover:text-[#F4F5F7] border border-[#262A36]"),
            },
            [
              copied ? Icon("Check", { size: 13 }) : Icon("Copy", { size: 13 }),
              m("span", copied ? ui.copied : ui.copy),
            ]
          ),
        ]),
        m("pre", { class: "p-5 text-xs sm:text-sm font-mono text-[#E5E7EB] overflow-x-auto leading-relaxed bg-[#0E1015]" },
          (() => {
            const html = highlightCode(code, lang);
            return m("code", { class: `language-${lang}` }, html !== null ? m.trust(html) : code);
          })()
        ),
      ]);
    },
  };

  window.ZRUN.components.DocCodeCard = DocCodeCard;
})();
