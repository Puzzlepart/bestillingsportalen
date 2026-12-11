import { calculateAliasValue } from './calculateAlias'
import { resolveSpaceNames } from './resolveSpaceNames'

const globalRow = { prefixText: 'GRP_', suffixText: '_ALL' }
const type = { prefixText: '', suffixText: '_Team' }
const teamTemplate = { prefixText: 'PRJ_', suffixText: '' }
const empty = { prefixText: '', suffixText: '' }

describe('resolveSpaceNames', () => {
  describe('UseNamingConventions = true', () => {
    it('uses the global row when neither the type nor the template has text', () => {
      const names = resolveSpaceNames('Mitt område', {
        useNamingConventions: true,
        global: globalRow,
        type: empty,
        teamTemplate: empty
      })
      expect(names.level).toBe('global')
      expect(names.prefix).toBe('GRP_')
      expect(names.suffix).toBe('_ALL')
      expect(names.displayName).toBe('GRP_Mitt område_ALL')
      expect(names.inDisplayName).toBe(true)
      expect(names.spaceDisplayName).toBe('GRP_Mitt område_ALL')
      expect(names.alias).toBe('GRP_Mittomrde_ALL')
    })

    it('lets the type override the global row', () => {
      const names = resolveSpaceNames('Salg', {
        useNamingConventions: true,
        global: globalRow,
        type
      })
      expect(names.level).toBe('type')
      expect(names.displayName).toBe('Salg_Team')
      expect(names.spaceDisplayName).toBe('Salg_Team')
      expect(names.alias).toBe('Salg_Team')
      expect(names.prefix).toBe('')
      expect(names.suffix).toBe('_Team')
    })

    it('lets the Teams template override the type and the global row', () => {
      const names = resolveSpaceNames('Nytt bygg', {
        useNamingConventions: true,
        global: globalRow,
        type,
        teamTemplate
      })
      expect(names.level).toBe('teamTemplate')
      expect(names.displayName).toBe('PRJ_Nytt bygg')
      expect(names.alias).toBe('PRJ_Nyttbygg')
      expect(names.prefix).toBe('PRJ_')
      expect(names.suffix).toBe('')
    })

    it('takes a level as a whole and does not mix prefix and suffix across levels', () => {
      const names = resolveSpaceNames('Salg', {
        useNamingConventions: true,
        global: globalRow,
        type: { prefixText: 'AVD_', suffixText: '' }
      })
      expect(names.level).toBe('type')
      expect(names.displayName).toBe('AVD_Salg')
      expect(names.suffix).toBe('')
    })

    it('falls through a type or template with only empty text', () => {
      const names = resolveSpaceNames('Salg', {
        useNamingConventions: true,
        global: globalRow,
        type: empty,
        teamTemplate: { prefixText: undefined, suffixText: undefined }
      })
      expect(names.level).toBe('global')
    })

    it('uses the title as it is when no level has a convention', () => {
      const names = resolveSpaceNames('Mitt område', {
        useNamingConventions: true,
        global: empty,
        type: empty
      })
      expect(names.level).toBe('none')
      expect(names.displayName).toBe('Mitt område')
      expect(names.spaceDisplayName).toBe('Mitt område')
      expect(names.alias).toBe('Mittomrde')
      expect(names.prefix).toBe('')
      expect(names.suffix).toBe('')
    })

    it('copes with a missing global row', () => {
      const names = resolveSpaceNames('Salg', { useNamingConventions: true })
      expect(names.level).toBe('none')
      expect(names.displayName).toBe('Salg')
    })
  })

  describe('UseNamingConventions = false', () => {
    it("puts the type's prefix and suffix in the alias, but not in the display name", () => {
      const names = resolveSpaceNames('Salg og marked', {
        useNamingConventions: false,
        global: globalRow,
        type
      })
      expect(names.level).toBe('type')
      expect(names.displayName).toBe('Salg og marked')
      expect(names.inDisplayName).toBe(false)
      expect(names.alias).toBe('Salgogmarked_Team')
    })

    it('keeps the request fields as they were before 1.3.0', () => {
      const title = 'Salg og marked'
      const typeConvention = { prefixText: 'AVD_', suffixText: '_Team' }
      const names = resolveSpaceNames(title, {
        useNamingConventions: false,
        global: globalRow,
        type: typeConvention,
        teamTemplate
      })
      // The values useProvisionDrawer wrote before the change
      expect(names.spaceDisplayName).toBe(`AVD_${title}_Team`)
      expect(names.alias).toBe(`AVD_${calculateAliasValue(title, typeConvention)}_Team`)
      expect(names.prefix).toBe('AVD_')
      expect(names.suffix).toBe('_Team')
    })

    it('ignores the global row and the Teams template', () => {
      const names = resolveSpaceNames('Salg', {
        useNamingConventions: false,
        global: globalRow,
        type: empty,
        teamTemplate
      })
      expect(names.level).toBe('none')
      expect(names.displayName).toBe('Salg')
      expect(names.spaceDisplayName).toBe('Salg')
      expect(names.alias).toBe('Salg')
      expect(names.prefix).toBe('')
      expect(names.suffix).toBe('')
    })

    it('copes with a missing type', () => {
      const names = resolveSpaceNames('Salg', { useNamingConventions: false, global: globalRow })
      expect(names.level).toBe('none')
      expect(names.alias).toBe('Salg')
    })

    it('gives a Viva Engage community the prefix and suffix in the display name', () => {
      const names = resolveSpaceNames('Fagforum', {
        useNamingConventions: false,
        type: { prefixText: 'VE_', suffixText: '' },
        isVivaEngage: true
      })
      expect(names.displayName).toBe('VE_Fagforum')
      expect(names.inDisplayName).toBe(true)
      expect(names.spaceDisplayName).toBe('VE_Fagforum')
    })
  })

  describe('alias', () => {
    it('reserves room for the prefix and suffix within 64 characters', () => {
      const names = resolveSpaceNames('a'.repeat(80), {
        useNamingConventions: true,
        global: globalRow
      })
      expect(names.alias).toHaveLength(64)
      expect(names.alias.startsWith('GRP_')).toBe(true)
      expect(names.alias.endsWith('_ALL')).toBe(true)
    })

    it('is the prefix and suffix alone while the title is empty', () => {
      const names = resolveSpaceNames('', { useNamingConventions: true, global: globalRow })
      expect(names.alias).toBe('GRP__ALL')
      expect(names.displayName).toBe('GRP__ALL')
    })
  })
})
