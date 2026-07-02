import { Block, Field } from 'payload'
import Editor from '../../components/Editor'
import { HeadingFeature, lexicalEditor, lexicalHTML } from '@payloadcms/richtext-lexical'
import { lexicalConfig } from './lib/editor-config'

const MarkdownBlock: Block = {
  slug: 'markdown',
  labels: {
    singular: 'Markdown',
    plural: 'Markdown',
  },
  fields: [
    {
      name: 'content',
      type: 'code',
      label: 'Content',
      admin: {
        language: 'markdown',
      },
      // admin: {
      //   components: {
      //     Field: Editor,
      //   },
      // },
    },
  ],
}

const RichTextArea: Block = {
  slug: 'rich-text-area',
  labels: {
    singular: 'Rich Text Area',
    plural: 'Rich Text Areas',
  },
  fields: [
    {
      name: 'content',
      type: 'richText',
      label: 'Content',
      editor: lexicalEditor(lexicalConfig),
    },
    lexicalHTML('content', { name: 'html' }),
  ],
}

const ImageBlock: Block = {
  slug: 'image',
  labels: {
    singular: 'Image',
    plural: 'Images',
  },
  fields: [
    {
      name: 'image',
      type: 'upload',
      relationTo: 'media',
      label: 'Image',
    },
  ],
}

export const FormBlock: Block = {
  slug: 'formBlock',
  fields: [
    {
      name: 'form',
      type: 'relationship',
      relationTo: 'forms',
      required: true,
    },
    {
      name: 'enableIntro',
      type: 'checkbox',
      label: 'Enable Intro Content',
    },
    {
      name: 'introContent',
      type: 'richText',
      admin: {
        condition: (_, { enableIntro }) => Boolean(enableIntro),
      },
      editor: lexicalEditor({
        features: ({ rootFeatures }) => {
          return [...rootFeatures, HeadingFeature({ enabledHeadingSizes: ['h1', 'h2', 'h3'] })]
        },
      }),
      label: 'Intro Content',
    },
    lexicalHTML('introContent', { name: 'introHtml' }),
  ],
  graphQL: {
    singularName: 'FormBlock',
  },
  labels: {
    plural: 'Form Blocks',
    singular: 'Form Block',
  },
}

export const ProfileOverviewBlock: Block = {
  slug: 'profile-overview',
  labels: {
    singular: 'Profile Overview',
    plural: 'Profile Overviews',
  },
  fields: [
    {
      name: 'eyebrow',
      type: 'text',
      label: 'Eyebrow',
      admin: {
        description: 'e.g. job title. Falls back to Site Settings job title if left blank.',
      },
    },
    {
      name: 'heading',
      type: 'text',
      label: 'Heading',
      defaultValue: 'What I build',
    },
    {
      name: 'bio',
      type: 'textarea',
      label: 'Bio',
      admin: {
        description: 'Falls back to Site Settings professional bio if left blank.',
      },
    },
    {
      name: 'showProfileLinks',
      type: 'checkbox',
      label: 'Show profile links',
      defaultValue: true,
    },
  ],
}

const ContentArea: Field = {
  name: 'contentArea',
  type: 'blocks',
  labels: {
    singular: 'Content Area',
    plural: 'Content Areas',
  },
  blocks: [MarkdownBlock, RichTextArea, ImageBlock, FormBlock, ProfileOverviewBlock],
}

export default ContentArea
