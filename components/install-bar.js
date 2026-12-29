/* global m */
(function () {
  "use strict";

  const { Lang } = window.ZRUN;

  const InstallBar = {
    oninit(vnode) {
      vnode.state.active = "bash";
    },
    view(vnode) {
      const { CopyBlock } = window.ZRUN.components;
      const tabs = Lang.t().installTabs;
      const current = tabs.find((x) => x.id === vnode.state.active) || tabs[0];
      return m("div", { class: "w-full max-w-2xl min-w-0" }, [
        m("div", { class: "flex flex-wrap items-center gap-1.5 mb-2.5" },
          tabs.map((tab) => {
            const active = tab.id === current.id;
            return m(
              "button",
              {
                type: "button",
                onclick: () => { vnode.state.active = tab.id; },
                class:
                  "px-3 py-1 rounded-lg text-xs font-medium transition-colors cursor-pointer " +
                  (active
                    ? "bg-[#F5A623]/15 text-[#F5A623] border border-[#F5A623]/40"
                    : "text-[#949BA8] hover:text-[#F4F5F7] border border-transparent hover:bg-[#1B1E27]"),
              },
              tab.label
            );
          })
        ),
        m(CopyBlock, { text: current.cmd }),
        m("p", { class: "mt-2 text-xs text-[#949BA8]" }, current.note),
      ]);
    },
  };

  window.ZRUN.components.InstallBar = InstallBar;
})();
