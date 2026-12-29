// Verstuurt Discord-logs, met screenshot als bijlage. 'on' zonder onNet: spelers kunnen dit niet aanroepen
const https = require('https')

on('glrp:ac:webhook', (url, payload, foto) => {
  try {
    let body = Buffer.from(payload)
    let type = 'application/json'
    if (foto) {
      const data = JSON.parse(payload)
      data.embeds[0].image = { url: 'attachment://bewijs.jpg' }
      const b = '----glrpac' + Date.now()
      body = Buffer.concat([
        Buffer.from(`--${b}\r\nContent-Disposition: form-data; name="payload_json"\r\n\r\n${JSON.stringify(data)}\r\n`),
        Buffer.from(`--${b}\r\nContent-Disposition: form-data; name="files[0]"; filename="bewijs.jpg"\r\nContent-Type: image/jpeg\r\n\r\n`),
        Buffer.from(foto.replace(/^data:[^,]*,/, ''), 'base64'),
        Buffer.from(`\r\n--${b}--\r\n`)
      ])
      type = `multipart/form-data; boundary=${b}`
    }
    const req = https.request(url, { method: 'POST', headers: { 'Content-Type': type, 'Content-Length': body.length } }, (res) => {
      if (res.statusCode > 299) console.log(`^1[anticheat]^7 webhook fout ${res.statusCode}`)
      res.resume()
    })
    req.on('error', (e) => console.log(`^1[anticheat]^7 webhook fout: ${e.message}`))
    req.end(body)
  } catch (e) {
    console.log(`^1[anticheat]^7 webhook fout: ${e.message}`)
  }
})
