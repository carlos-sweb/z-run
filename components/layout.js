/* global m */
(function () {
  "use strict";

  function Layout(content) {
    const { Navbar, Footer } = window.ZRUN.components;
    return m("div", { class: "theme-bg min-h-screen flex flex-col bg-[#0B0C10]" }, [
      m(Navbar),
      m("main", { class: "flex-1" }, content),
      m(Footer),
    ]);
  }

  window.ZRUN.components.Layout = Layout;
})();
