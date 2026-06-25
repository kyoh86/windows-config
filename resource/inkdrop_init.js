inkdrop.onAppReady(() => {
  if (typeof process === 'undefined' || process.env.INKDROP_START_MINIMIZED !== '1') {
    return
  }

  setTimeout(() => {
    const win = inkdrop.window
    if (win && typeof win.minimize === 'function') {
      win.minimize()
    }
  }, 1000)
})
