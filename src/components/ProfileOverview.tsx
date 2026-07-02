interface ProfileLink {
  label: string
  url: string
}

interface Props {
  eyebrow?: string | null
  heading?: string | null
  bio?: string | null
  profileLinks?: ProfileLink[]
}

function ProfileOverview({ eyebrow, heading, bio, profileLinks = [] }: Props) {
  if (!bio && !profileLinks.length) return null

  return (
    <section className="profile-overview">
      <div>
        {eyebrow && <p className="eyebrow">{eyebrow}</p>}
        {heading && <h2>{heading}</h2>}
        {bio && <p>{bio}</p>}
      </div>
      {!!profileLinks.length && (
        <ul>
          {profileLinks.map((link) => (
            <li key={link.url}>
              <a href={link.url} target="_blank" rel="noopener noreferrer" className="text-link">
                {link.label}
              </a>
            </li>
          ))}
        </ul>
      )}
    </section>
  )
}

export default ProfileOverview
