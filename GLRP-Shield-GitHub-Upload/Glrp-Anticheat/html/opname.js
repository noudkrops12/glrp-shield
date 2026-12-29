// Leest het spelbeeld uit via de game-view textuur van FiveM.
// Techniek uit screenshot-basic (c) 2019 The CitizenFX Developers, MIT-licentie.
let opname = null

function maakOpname() {
  const canvas = document.createElement('canvas')
  const gl = canvas.getContext('webgl', { antialias: false, alpha: false })
  if (!gl) throw new Error('WebGL niet beschikbaar')
  const shader = (soort, bron) => {
    const s = gl.createShader(soort)
    gl.shaderSource(s, bron)
    gl.compileShader(s)
    return s
  }
  const prog = gl.createProgram()
  gl.attachShader(prog, shader(gl.VERTEX_SHADER, 'attribute vec2 p; varying vec2 uv; void main(){ uv = p * 0.5 + 0.5; gl_Position = vec4(p, 0.0, 1.0); }'))
  gl.attachShader(prog, shader(gl.FRAGMENT_SHADER, 'precision mediump float; varying vec2 uv; uniform sampler2D t; void main(){ gl_FragColor = vec4(texture2D(t, uv).rgb, 1.0); }'))
  gl.linkProgram(prog)
  gl.useProgram(prog)
  gl.bindBuffer(gl.ARRAY_BUFFER, gl.createBuffer())
  gl.bufferData(gl.ARRAY_BUFFER, new Float32Array([-1, -1, 1, -1, -1, 1, 1, 1]), gl.STATIC_DRAW)
  const p = gl.getAttribLocation(prog, 'p')
  gl.enableVertexAttribArray(p)
  gl.vertexAttribPointer(p, 2, gl.FLOAT, false, 0, 0)

  gl.bindTexture(gl.TEXTURE_2D, gl.createTexture())
  gl.texImage2D(gl.TEXTURE_2D, 0, gl.RGBA, 1, 1, 0, gl.RGBA, gl.UNSIGNED_BYTE, new Uint8Array([0, 0, 0, 255]))
  const zet = (naam, waarde) => gl.texParameterf(gl.TEXTURE_2D, naam, waarde)
  zet(gl.TEXTURE_MAG_FILTER, gl.LINEAR)
  zet(gl.TEXTURE_MIN_FILTER, gl.LINEAR)
  zet(gl.TEXTURE_WRAP_S, gl.CLAMP_TO_EDGE)
  // precies deze reeks maakt er in FiveM het spelbeeld van
  for (const w of [gl.CLAMP_TO_EDGE, gl.MIRRORED_REPEAT, gl.REPEAT, gl.CLAMP_TO_EDGE]) zet(gl.TEXTURE_WRAP_T, w)
  return { canvas, gl }
}

addEventListener('message', ({ data: m }) => {
  if (m.actie !== 'maakfoto') return
  try {
    opname = opname || maakOpname()
    const { canvas, gl } = opname
    canvas.width = Math.min(960, innerWidth)
    canvas.height = Math.round((canvas.width * innerHeight) / innerWidth)
    setTimeout(() => {
      gl.viewport(0, 0, canvas.width, canvas.height)
      gl.drawArrays(gl.TRIANGLE_STRIP, 0, 4)
      post('foto', { beeld: canvas.toDataURL('image/jpeg', m.kwaliteit || 0.5) })
    }, 50)
  } catch (e) {
    post('foto', { fout: e.message })
  }
})
