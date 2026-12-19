import { expect, test } from 'claude-code/testing'

import { highestPicture, imagesFolder, isUserFolder, pictureLines, picturesAfter, tmpBase } from './pictures'

test('the temp base is CLAUDE_CODE_TMPDIR, else /tmp, with no trailing /', () => {
  expect(tmpBase(undefined)).toBe('/tmp')
  expect(tmpBase('')).toBe('/tmp')
  expect(tmpBase('/private/var/claude/')).toBe('/private/var/claude')
})

test("a user's folder is claude-<uid>, nothing else beside it", () => {
  expect(isUserFolder('claude-501')).toBe(true)
  expect(isUserFolder('claude-pdf-1')).toBe(false)
  expect(isUserFolder('com.apple.launchd')).toBe(false)
})

test("a session's pictures sit in its images folder", () => {
  expect(imagesFolder('/tmp', 'claude-501', '-Users-zoe-work', 'abc')).toBe('/tmp/claude-501/-Users-zoe-work/abc/images')
})

test('the pictures numbered above the last one seen, in their order, by number not by name', () => {
  const names = ['10.png', '2.png', '3.jpeg', '9.png', 'notes.txt', '1.png.tmp.42', '4.PNG']
  expect(picturesAfter(names, 2)).toEqual([
    { name: '3.jpeg', number: 3 },
    { name: '9.png', number: 9 },
    { name: '10.png', number: 10 },
  ])
  expect(picturesAfter(names, 10)).toEqual([])
  expect(highestPicture(names)).toBe(10)
  expect(highestPicture([])).toBe(0)
})

test('one line per saved picture, its path whole', () => {
  expect(pictureLines(['/tmp/claude-501/p/s/images/3.png', '/tmp/claude-501/p/s/images/4.png'], 2, null)).toEqual([
    'Picture: /tmp/claude-501/p/s/images/3.png',
    'Picture: /tmp/claude-501/p/s/images/4.png',
  ])
})

test('a picture attached but not found saved still gets a line, saying where the band looked', () => {
  expect(pictureLines([], 1, '/tmp/claude-501/p/s/images')).toEqual([
    'Picture: attached, but not saved where the band looks (/tmp/claude-501/p/s/images)',
  ])
  expect(pictureLines(['/x/images/5.png'], 2, null)).toEqual([
    'Picture: /x/images/5.png',
    'Picture: attached, but not saved where the band looks (no images folder for this session yet)',
  ])
})

test('no picture, no line; a saved one the prompt did not report still gets its line', () => {
  expect(pictureLines([], 0, null)).toEqual([])
  expect(pictureLines(['/x/images/6.png'], 0, '/x/images')).toEqual(['Picture: /x/images/6.png'])
})
